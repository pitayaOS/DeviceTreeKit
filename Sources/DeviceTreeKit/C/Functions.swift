// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

// Functions on the C structures, callable from Swift. Names, parameters and results are those of
// Apple's framework.
//
// The caller keeps the memory valid that a structure points to. The size in it is what everything is
// checked against, so damaged data ends an iteration early and is never read past its end. The
// functions return `false` and leave their results alone if there is nothing to return.

/// Always returns `false`. ``DeviceTree/fromRegistry()`` reads the running machine's tree.
public func __swift_device_tree_global(_ tree: UnsafeMutablePointer<device_tree>) -> Bool {
    false
}

/// Checks a tree, and describes the memory it is in without copying it.
public func __swift_device_tree_init(
    _ data: UnsafeRawPointer,
    _ size: Int,
    _ tree: UnsafeMutablePointer<device_tree>
) -> Bool {
    let node = device_tree_node(base: data, size: size)
    guard TreeStorage(borrowing: node.bytes).isIntact else { return false }
    tree.pointee = device_tree(base: data, size: size)
    return true
}

/// Finds the node that contains all others.
public func __swift_device_tree_root(
    _ tree: device_tree,
    _ node: UnsafeMutablePointer<device_tree_node>
) -> Bool {
    let storage = TreeStorage(borrowing: device_tree_node(base: tree.base, size: tree.size).bytes)
    guard storage.isIntact else { return false }
    node.pointee = device_tree_node(base: tree.base, size: storage.end)
    return true
}

// MARK: - Children

/// Sets an iterator to a node's first child, or to the end if it has none.
public func __swift_device_tree_node_children_iterator_init(
    _ node: device_tree_node,
    _ iterator: UnsafeMutablePointer<device_tree_node_children_iterator>
) -> Bool {
    guard let header = try? node.bytes.nodeHeader(at: 0, policy: { _ in }) else { return false }
    iterator.pointee = .init(node: node, index: 0, offset: header.end)
    return true
}

/// Whether an iterator is at the end.
public func __swift_device_tree_node_children_iterator_end(
    _ iterator: UnsafePointer<device_tree_node_children_iterator>
) -> Bool {
    let iterator = iterator.pointee
    return !(0..<(iterator.node.counts?.children ?? 0)).contains(iterator.index)
}

/// Moves an iterator to the next child, and returns whether it is at the end then.
public func __swift_device_tree_node_children_iterator_next(
    _ iterator: UnsafeMutablePointer<device_tree_node_children_iterator>
) -> Bool {
    guard !__swift_device_tree_node_children_iterator_end(iterator) else { return true }
    var child = device_tree_node()
    guard __swift_device_tree_node_children_iterator_node(iterator, &child) else {
        iterator.pointee.index = iterator.pointee.node.counts?.children ?? 0
        return true
    }
    iterator.pointee.index += 1
    iterator.pointee.offset += child.size
    return __swift_device_tree_node_children_iterator_end(iterator)
}

/// Finds the child at an iterator's position.
///
/// This and moving to the next child check the child with everything below it each time, so visiting a
/// whole tree this way takes longer the deeper it is. ``DeviceTreeNode`` checks only once.
public func __swift_device_tree_node_children_iterator_node(
    _ iterator: UnsafePointer<device_tree_node_children_iterator>,
    _ node: UnsafeMutablePointer<device_tree_node>
) -> Bool {
    guard let bytes = iterator.pointee.childBytes else { return false }
    let storage = TreeStorage(borrowing: bytes)
    guard storage.isIntact else { return false }
    node.pointee = device_tree_node(base: bytes.baseAddress, size: storage.end)
    return true
}

// MARK: - Properties

/// Finds the value of the first property with the given name.
public func __swift_device_tree_node_property(
    _ node: device_tree_node,
    _ name: UnsafePointer<CChar>,
    _ data: UnsafeMutablePointer<UnsafeRawPointer?>,
    _ size: UnsafeMutablePointer<Int>
) -> Bool {
    let name = nameBytes(name)
    var iterator = device_tree_node_property_iterator()
    guard __swift_device_tree_node_property_iterator_init(node, &iterator) else { return false }
    while let property = iterator.property(owner: nil) {
        if property.nameBytes == name {
            data.pointee = property.data.baseAddress
            size.pointee = property.data.count
            return true
        }
        _ = __swift_device_tree_node_property_iterator_next(&iterator)
    }
    return false
}

/// Sets an iterator to a node's first property, or to the end if it has none.
public func __swift_device_tree_node_property_iterator_init(
    _ node: device_tree_node,
    _ iterator: UnsafeMutablePointer<device_tree_node_property_iterator>
) -> Bool {
    guard node.counts != nil else { return false }
    iterator.pointee = .init(node: node, index: 0, offset: Layout.nodeHeaderSize)
    return true
}

/// Whether an iterator is at the end.
public func __swift_device_tree_node_property_iterator_end(
    _ iterator: UnsafePointer<device_tree_node_property_iterator>
) -> Bool {
    let iterator = iterator.pointee
    return !(0..<(iterator.node.counts?.properties ?? 0)).contains(iterator.index)
}

/// Moves an iterator to the next property, and returns whether it is at the end then.
public func __swift_device_tree_node_property_iterator_next(
    _ iterator: UnsafeMutablePointer<device_tree_node_property_iterator>
) -> Bool {
    guard !__swift_device_tree_node_property_iterator_end(iterator) else { return true }
    guard let end = iterator.pointee.endOfProperty else {
        iterator.pointee.index = iterator.pointee.node.counts?.properties ?? 0
        return true
    }
    iterator.pointee.index += 1
    iterator.pointee.offset = end
    return __swift_device_tree_node_property_iterator_end(iterator)
}

/// Finds the name of the property at an iterator's position. The size is without the terminating NUL,
/// unlike the count of ``DeviceTreeNodeProperty/name``.
public func __swift_device_tree_node_property_iterator_name(
    _ iterator: UnsafePointer<device_tree_node_property_iterator>,
    _ name: UnsafeMutablePointer<UnsafePointer<CChar>?>,
    _ size: UnsafeMutablePointer<Int>
) -> Bool {
    guard let property = iterator.pointee.property(owner: nil) else { return false }
    name.pointee = property.name.baseAddress
    size.pointee = property.name.count - 1
    return true
}

/// Finds the value of the property at an iterator's position.
public func __swift_device_tree_node_property_iterator_data(
    _ iterator: UnsafePointer<device_tree_node_property_iterator>,
    _ data: UnsafeMutablePointer<UnsafeRawPointer?>,
    _ size: UnsafeMutablePointer<Int>
) -> Bool {
    guard let property = iterator.pointee.property(owner: nil) else { return false }
    data.pointee = property.data.baseAddress
    size.pointee = property.data.count
    return true
}

// MARK: - Paths

/// Visits a node and all nodes below it, parents before children.
///
/// The callback receives the context and a path that is valid during the call, and returns `true` to
/// stop. The result is whether it has done so.
public func __swift_device_tree_node_iterate_recursive(
    _ node: device_tree_node,
    _ callback: @convention(c) (UnsafeMutableRawPointer?, OpaquePointer) -> Bool,
    _ context: UnsafeMutableRawPointer?
) -> Bool {
    let node = DeviceTreeNode(nodeData: node)
    guard node.storage.isIntact else { return false }
    return node.iterateChildrenRecursively { path in
        withExtendedLifetime(path) { callback(context, path.wrapped) }
    }
}

/// The number of nodes in a path.
public func __swift_device_tree_node_path_size(_ path: OpaquePointer) -> Int {
    DeviceTreeNodePath(wrapped: path).count()
}

/// Finds a node in a path. Index 0 is the visited node.
public func __swift_device_tree_node_path_node(
    _ path: OpaquePointer,
    _ index: Int,
    _ node: UnsafeMutablePointer<device_tree_node>
) -> Bool {
    let path = DeviceTreeNodePath(wrapped: path)
    guard (0..<path.count()).contains(index) else { return false }
    node.pointee = path[index].wrapped
    return true
}
