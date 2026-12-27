// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

import DeviceTreeKit
import Testing

/// Calls the body with a copy of the data in memory of exactly its size.
private func withMemory<Result>(
    of data: some Collection<UInt8>,
    _ body: (device_tree_node) throws -> Result
) rethrows -> Result {
    let memory = UnsafeMutableRawBufferPointer.allocate(byteCount: data.count, alignment: 16)
    defer { memory.deallocate() }
    memory.copyBytes(from: data)
    return try body(device_tree_node(base: memory.baseAddress, size: memory.count))
}

private func properties(of node: device_tree_node) -> [(name: [UInt8], data: [UInt8])] {
    var result: [(name: [UInt8], data: [UInt8])] = []
    var iterator = device_tree_node_property_iterator()
    guard __swift_device_tree_node_property_iterator_init(node, &iterator) else { return [] }
    while !__swift_device_tree_node_property_iterator_end(&iterator) {
        var (name, nameSize) = (nil as UnsafePointer<CChar>?, 0)
        var (data, dataSize) = (nil as UnsafeRawPointer?, 0)
        guard __swift_device_tree_node_property_iterator_name(&iterator, &name, &nameSize),
            __swift_device_tree_node_property_iterator_data(&iterator, &data, &dataSize)
        else { break }
        result.append((
            Array(UnsafeRawBufferPointer(start: name, count: nameSize)),
            Array(UnsafeRawBufferPointer(start: data, count: dataSize))))
        _ = __swift_device_tree_node_property_iterator_next(&iterator)
    }
    return result
}

private func children(of node: device_tree_node) -> [device_tree_node] {
    var result: [device_tree_node] = []
    var iterator = device_tree_node_children_iterator()
    guard __swift_device_tree_node_children_iterator_init(node, &iterator) else { return [] }
    var child = device_tree_node()
    while __swift_device_tree_node_children_iterator_node(&iterator, &child) {
        result.append(child)
        if __swift_device_tree_node_children_iterator_next(&iterator) { break }
    }
    return result
}

/// The names of a node and everything below it, found with the C structures alone.
private func names(below node: device_tree_node, depth: Int = 0) -> [String] {
    let name = properties(of: node).first { $0.name == Array("name".utf8) }
    let below = depth < DeviceTree.maximumDepth
        ? children(of: node).flatMap { names(below: $0, depth: depth + 1) } : []
    return [String(decoding: name?.data.dropLast() ?? [], as: UTF8.self)] + below
}

@Suite struct CStructures {
    let data: [UInt8]
    let allNames = ["device-tree", "chosen", "cpus", "cpu0", "cpu1"]

    init() throws {
        data = try sample.serialized()
    }

    @Test func opening() {
        withMemory(of: data) { memory in
            var tree = device_tree()
            #expect(__swift_device_tree_init(memory.base!, memory.size, &tree))
            #expect(tree.base == memory.base && tree.size == data.count)
            var root = device_tree_node()
            #expect(__swift_device_tree_root(tree, &root))
            #expect(names(below: root) == allNames)

            var untouched = device_tree()
            #expect(!__swift_device_tree_init(memory.base!, memory.size - 1, &untouched))
            #expect(!__swift_device_tree_init(memory.base!, -1, &untouched))
            #expect(!__swift_device_tree_global(&untouched))
            #expect(untouched.base == nil)
            #expect(!__swift_device_tree_root(device_tree(), &root))
        }
    }

    /// A node's size is that of the node with everything below it.
    @Test func sizes() throws {
        let cpus = try #require(sample.node(at: "/cpus"))
        let size = try EditableDeviceTree(root: cpus).serialized().count
        withMemory(of: data + [1, 2, 3, 4]) { memory in
            var root = device_tree_node()
            let tree = device_tree(base: memory.base, size: memory.size)
            #expect(__swift_device_tree_root(tree, &root))
            #expect(root.size == data.count)
            #expect(children(of: root).map(\.size).last == size)
            #expect(DeviceTreeNode(nodeData: memory).wrapped.size == memory.size)
        }
        let tree = try DeviceTree(parsing: data + [1, 2, 3, 4])
        #expect(tree.wrapped.size == data.count + 4)
        #expect(tree.root()?.wrapped.size == data.count)
        #expect(tree.node(at: "/cpus")?.wrapped.size == size)
    }

    @Test func iterators() {
        withMemory(of: data) { root in
            #expect(properties(of: root).map(\.name.count) == [10, 4, 14, 13])
            var iterator = device_tree_node_children_iterator()
            #expect(__swift_device_tree_node_children_iterator_init(root, &iterator))
            #expect(!__swift_device_tree_node_children_iterator_end(&iterator))
            // The result of next is whether the end is reached.
            #expect(!__swift_device_tree_node_children_iterator_next(&iterator))
            #expect(__swift_device_tree_node_children_iterator_next(&iterator))
            #expect(__swift_device_tree_node_children_iterator_next(&iterator))
            #expect(__swift_device_tree_node_children_iterator_end(&iterator))
            #expect(iterator.index == 2 && iterator.offset == data.count)
        }
    }

    @Test func propertyByName() {
        withMemory(of: data) { root in
            var (value, size) = (nil as UnsafeRawPointer?, -1)
            #expect(!__swift_device_tree_node_property(root, "missing", &value, &size))
            #expect(value == nil && size == -1)
            #expect(__swift_device_tree_node_property(root, "#address-cells", &value, &size))
            #expect(Array(UnsafeRawBufferPointer(start: value, count: size)) == [2, 0, 0, 0])
        }
    }

    @Test func recursion() {
        withMemory(of: data) { root in
            var paths: [String] = []
            let stopped = withUnsafeMutablePointer(to: &paths) { paths in
                __swift_device_tree_node_iterate_recursive(root, { context, path in
                    let paths = context!.assumingMemoryBound(to: [String].self)
                    paths.pointee.append(DeviceTreeNodePath(wrapped: path).description)
                    var node = device_tree_node()
                    let size = __swift_device_tree_node_path_size(path)
                    return !__swift_device_tree_node_path_node(path, size - 1, &node)
                        || __swift_device_tree_node_path_node(path, size, &node)
                        || __swift_device_tree_node_path_node(path, -1, &node)
                }, paths)
            }
            #expect(!stopped)
            #expect(paths.count == 5 && paths.last == "/device-tree/cpus/cpu1")
        }
    }

    @Test func wrappedMembers() throws {
        let tree = try DeviceTree(parsing: data)
        let root = try #require(tree.root())
        try withExtendedLifetime(tree) {
            #expect(tree.wrapped.size == data.count)
            #expect(root.wrapped.base == tree.wrapped.base)
            #expect(names(below: root.wrapped) == allNames)
            let cpus = try #require(root.child(named: "cpus"))
            let same = DeviceTreeNode(nodeData: cpus.wrapped)
            #expect(same == cpus && same.wrapped.size == cpus.wrapped.size)
            #expect(same.children().map(\.name) == ["cpu0", "cpu1"])

            var iterator = root.children().makeIterator()
            let start = iterator.wrapped
            _ = (iterator.next(), iterator.next())
            iterator.wrapped = start
            #expect(iterator.next()?.name == "chosen")
            iterator.wrapped = same.children().makeIterator().wrapped
            #expect(iterator.next()?.name == "cpu0")
            iterator.wrapped = nil
            #expect(iterator.next() == nil)

            var properties = root.properties().makeIterator()
            _ = properties.next()
            #expect(properties.wrapped?.index == 1)
            properties.wrapped = cpus.properties().makeIterator().wrapped
            #expect(properties.next()?.string == "cpus")
            #expect(properties.next() == nil)
        }
    }

    @Test func nothing() {
        let node = DeviceTreeNode(nodeData: device_tree_node())
        #expect(node.id == nil && node.name == nil)
        #expect(node.children().map(\.name).isEmpty && node.properties().map(\.bytes).isEmpty)
    }

    @Test func callbackStops() {
        withMemory(of: data) { root in
            var count = 0
            let stopped = __swift_device_tree_node_iterate_recursive(root, { context, path in
                context!.assumingMemoryBound(to: Int.self).pointee += 1
                return DeviceTreeNodePath(wrapped: path)[0].name == "cpus"
            }, &count)
            #expect(stopped)
            #expect(count == 3)
        }
    }

    @Test func misalignedMemory() {
        withMemory(of: [0] + data) { memory in
            let root = device_tree_node(base: memory.base! + 1, size: data.count)
            #expect(names(below: root) == allNames)
            #expect(DeviceTreeNode(nodeData: root).child(named: "cpus")?.children().map(\.name)
                == ["cpu0", "cpu1"])
        }
    }

    @Test func tooDeep() {
        let level: [UInt8] = [0, 0, 0, 0, 1, 0, 0, 0]
        func check(depth: Int, isIntact: Bool) {
            let data = Array(repeatElement(level, count: depth).joined()) + Array(repeating: 0, count: 8)
            withMemory(of: data) { memory in
                var (tree, root) = (device_tree(), device_tree_node())
                #expect(__swift_device_tree_init(memory.base!, memory.size, &tree) == isIntact)
                let memoryAsTree = device_tree(base: memory.base, size: memory.size)
                #expect(__swift_device_tree_root(memoryAsTree, &root) == isIntact)
                var visits = 0
                _ = __swift_device_tree_node_iterate_recursive(memory, { context, _ in
                    context!.assumingMemoryBound(to: Int.self).pointee += 1
                    return false
                }, &visits)
                #expect(visits == (isIntact ? depth + 1 : 0))
            }
        }
        check(depth: DeviceTree.maximumDepth, isIntact: true)
        check(depth: DeviceTree.maximumDepth + 1, isIntact: false)
        check(depth: 100_000, isIntact: false)
    }

    /// Data that nothing has checked before is never read past its end.
    @Test func damagedData() {
        func readEverything(_ data: some Collection<UInt8>) {
            withMemory(of: data) { root in
                _ = names(below: root)
                _ = DeviceTreeNode(nodeData: root).debugDescription
            }
        }
        func readFromWrongOffsets(_ data: some Collection<UInt8>) {
            withMemory(of: data) { root in
                for offset in [-1, 1, data.count - 1, data.count, .max] {
                    var child = device_tree_node_children_iterator(node: root, index: 0, offset: offset)
                    var node = device_tree_node()
                    _ = __swift_device_tree_node_children_iterator_node(&child, &node)
                    _ = __swift_device_tree_node_children_iterator_next(&child)
                    var iterator = DeviceTreeNode(nodeData: root).children().makeIterator()
                    iterator.wrapped = .init(node: root, index: 0, offset: offset)
                    while iterator.next() != nil {}
                    var property = DeviceTreeNode(nodeData: root).properties().makeIterator()
                    property.wrapped = .init(node: root, index: 0, offset: offset)
                    while property.next() != nil {}
                }
            }
        }
        for count in 0..<data.count { readEverything(data[..<count]) }
        for count in [0, 7, 8, 200, data.count] { readFromWrongOffsets(data[..<count]) }
        for offset in data.indices {
            for value: UInt8 in [0, 1, 0x7f, 0xff, data[offset] &+ 4] {
                var changed = data
                changed[offset] = value
                readEverything(changed)
            }
        }
    }
}
