// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

#if DEBUG
@testable import DeviceTreeKit
#else
import DeviceTreeKit
#endif
import Foundation
import Testing

private func read(_ tree: EditableDeviceTree) throws -> DeviceTree {
    try DeviceTree(parsing: tree.serialized())
}

/// Uses everything that reads from a tree's memory.
private func readEverything(in tree: DeviceTree) {
    guard let root = tree.root() else { return }
    _ = root.debugDescription
    _ = DeviceTreeNodeRepresentation(from: root)
    _ = tree.node(withHandle: 7)
    _ = tree.node(at: "/cpus/cpu0")
    root.iterateChildrenRecursively { path in
        _ = path.description
        for property in path[0].properties() {
            _ = (property.name.map { $0 }, property.data.map { $0 })
            _ = (property.strings, property.integers(as: UInt32.self))
        }
        return false
    }
}

@Suite struct Opening {
    @Test func copiesTheData() throws {
        let data = try sample.serialized()
        let memory = UnsafeMutableRawBufferPointer.allocate(byteCount: data.count, alignment: 16)
        defer { memory.deallocate() }
        memory.copyBytes(from: data)
        let tree = try #require(DeviceTree(data: UnsafeRawBufferPointer(memory)))
        for index in memory.indices { memory[index] = 0xff }
        #expect(tree.bytes == data)
        #expect(tree.root()?.name == "device-tree")
    }

    @Test func refusesWhatIsNotATree() throws {
        let data = try sample.serialized()
        for count in 0..<data.count {
            #expect(data[..<count].withUnsafeBytes { DeviceTree(data: $0) } == nil)
        }
        #expect(throws: DeviceTree.ParsingError(reason: .truncatedNode, offset: 0)) {
            try DeviceTree(parsing: [])
        }
    }

    @Test func acceptsBytesWithoutMeaning() throws {
        var data = try EditableDeviceTree(
            root: .init(properties: [.init(name: "ab", bytes: [1])])).serialized()
        data[8 + 5] = 9
        data[8 + 36 + 2] = 9
        data += [1, 2, 3]
        let property = try DeviceTree(parsing: data).root()?.property(named: "ab")
        #expect(property?.bytes == [1])
    }

    /// Whatever the change, reading an accepted tree stays within its memory.
    @Test func changedBytes() throws {
        let data = try sample.serialized()
        for offset in data.indices {
            for value: UInt8 in [0, 1, 0x7f, 0x80, 0xff, data[offset] ^ 1, data[offset] &+ 4] {
                var changed = data
                changed[offset] = value
                guard let tree = try? DeviceTree(parsing: changed) else { continue }
                readEverything(in: tree)
            }
        }
    }

    @Test func conversions() throws {
        let tree = try DeviceTree(sample)
        #expect(try tree.bytes == sample.serialized())
        #expect(try EditableDeviceTree(tree) == sample)
        let cpus = try #require(tree.node(at: "/cpus"))
        #expect(try EditableDeviceTree.Node(cpus) == sample.node(at: "/cpus"))
    }

    @Test func invalidPropertyName() throws {
        var data = try EditableDeviceTree(
            root: .init(properties: [.init(name: "x"), .init(name: "ab")])).serialized()
        data[8 + 36 + 1] = 0xff
        let tree = try DeviceTree(parsing: data)
        #expect(tree.root()?.properties().map { $0.nameString() } == ["x", "a\u{fffd}"])
        #expect(throws: DeviceTree.ParsingError(reason: .invalidName, offset: 44)) {
            try EditableDeviceTree(tree)
        }
    }
}

@Suite struct Reading {
    let root: DeviceTreeNode

    init() throws {
        root = try #require(try read(sample).root())
    }

    @Test func nodes() throws {
        #expect(root.children().map(\.name) == ["chosen", "cpus"])
        #expect(root.descendant(at: "cpus/cpu0")?.handle == 7)
        #expect(root.child(named: "cpu0") == nil)
        #expect(root.description == "device-tree - 4 properties")
        var iterator = root.children().makeIterator()
        _ = (iterator.next(), iterator.next())
        #expect(iterator.next() == nil)
        #expect(iterator.next() == nil)
    }

    @Test func identity() throws {
        let other = try #require(try read(sample).root())
        #expect(root.child(named: "cpus") == root.descendant(at: "cpus"))
        #expect(root.child(named: "cpus") != root.child(named: "chosen"))
        #expect(root != other)
        #expect(Set(root.children()).count == 2)
        #expect(root.id != root.child(named: "cpus")?.id)
    }

    @Test(arguments: [
        ([], ""), ([0], ""), ([0x41, 0x42], "AB"), ([0x61, 0, 0x62, 0], "a"),
        ([0xff, 0x41], "\u{fffd}A"),
    ] as [([UInt8], String)])
    func nodeNames(value: [UInt8], name: String) throws {
        let tree = try read(.init(root: .init(properties: [.init(name: "name", bytes: value)])))
        #expect(tree.root()?.name == name)
    }

    @Test func nodeWithoutName() throws {
        let node = try #require(try read(.init(root: .init())).root())
        #expect(node.name == nil)
        #expect(node.description == "(no name) - 0 properties")
        #expect(node.debugDescription == "(no name)\n\n")
    }

    @Test func properties() throws {
        let names = root.properties().map { $0.nameString() }
        #expect(names == ["compatible", "name", "#address-cells", "serial-number"])
        #expect(root.properties().map(\.isPlaceholder) == [false, false, false, true])
        let property = try #require(root.property(named: "#address-cells"))
        withExtendedLifetime(property) {
            #expect(property.name.last == 0)
            #expect(property.name.count == 15)
            #expect(Array(property.data) == [2, 0, 0, 0])
        }
        #expect(property.integer(as: UInt32.self) == 2)
        #expect(root.property(named: "compatible")?.strings == ["Example1,1", "Example"])
        #expect(root.property(named: "missing") == nil)
    }

    @Test func subscriptByName() throws {
        withExtendedLifetime(root) {
            #expect(root.properties()["#address-cells"].map(Array.init) == [2, 0, 0, 0])
            #expect(root.properties()["missing"] == nil)
        }
        let chosen = try #require(root.child(named: "chosen"))
        withExtendedLifetime(chosen) {
            #expect(chosen.properties()["empty"]?.count == 0)
            #expect(chosen.properties()["empty"]?.baseAddress != nil)
        }
    }

    @Test func firstOfEqualNames() throws {
        let tree = try read(.init(root: .init(properties: [
            .init(name: "a", bytes: [1]), .init(name: "a", bytes: [2]),
        ])))
        #expect(tree.root()?.property(named: "a")?.bytes == [1])
        #expect(tree.root()?.properties().map(\.bytes) == [[1], [2]])
    }

    #if DEBUG
    /// Each value alone keeps the memory it points to, and nothing keeps it any longer.
    @Test func lifetime() throws {
        func check(_ take: (DeviceTree) -> Any?) throws {
            weak var storage: TreeStorage?
            var value: Any?
            do {
                let tree = try read(sample)
                storage = tree.storage
                value = take(tree)
                #expect(value != nil)
            }
            #expect(storage != nil)
            withExtendedLifetime(value) {}
            value = nil
            #expect(storage == nil)
        }
        try check { $0 }
        try check { $0.root() }
        try check { $0.root()?.property(named: "compatible") }
        try check { $0.root()?.children().makeIterator() }
        try check { $0.root()?.child(named: "cpus")?.children().first { _ in true } }
        try check { $0.root()?.properties().makeIterator() }
        try check { tree in
            var path: DeviceTreeNodePath?
            tree.root()?.iterateChildrenRecursively { path = $0; return false }
            return path
        }
    }
    #endif

    /// Names are compared by their bytes, also where Swift takes strings for equal.
    @Test func composedLetters() throws {
        let (composed, decomposed) = ("\u{e9}", "e\u{301}")
        let editable = EditableDeviceTree(root: .init(
            properties: [.init(name: composed)], children: [.init(name: composed)]))
        let root = try #require(try read(editable).root())
        #expect(root.property(named: composed) != nil && root.property(named: decomposed) == nil)
        #expect(root.child(named: composed) != nil && root.child(named: decomposed) == nil)
        #expect(editable.root[composed] != nil && editable.root[decomposed] == nil)
        #expect(editable.root.child(named: composed) != nil)
        #expect(editable.root.child(named: decomposed) == nil)
        #expect(EditableDeviceTree.Property(name: composed) != .init(name: decomposed))
    }

    @Test func descriptionsHaveNoControlCharacters() throws {
        let tree = try read(.init(root: .init(name: "a\n\u{1b}[1m", properties: [.init(name: "b\r")])))
        let root = try #require(tree.root())
        #expect(root.description == "a..[1m - 2 properties")
        #expect(root.property(named: "b\r")?.description == "b.:  || [size 0]")
        #expect(root.name == "a\n\u{1b}[1m")
    }

    @Test func descriptions() throws {
        func describe(_ bytes: [UInt8]) throws -> String? {
            let tree = try read(.init(root: .init(properties: [.init(name: "a", bytes: bytes)])))
            return tree.root()?.properties().first { _ in true }?.description
        }
        #expect(try describe([]) == "a:  || [size 0]")
        #expect(try describe([0x7e, 0x7f, 0x80, 0x0a, 0x20]) == "a: 7e 7f 80 0a 20 |~... | [size 5]")
        #expect(try describe(Array(repeating: 0x41, count: 24))?.contains("...") == false)
        #expect(try describe(Array(0x41..<0x5a))
            == "a: 41 42 43 44 45 46 47 48...52 53 54 55 56 57 58 59 |ABCDEFGH...RSTUVWXY| [size 25]")
    }

    @Test func outline() throws {
        let tree = try read(.init(root: .init(name: "r", children: [
            .init(name: "a", children: [.init(name: "b")]), .init(),
        ])))
        #expect(tree.root()?.debugDescription == """
            r
             |   name: 72 00 |r.| [size 2]
             +-o a
             | |   name: 61 00 |a.| [size 2]
             | +-o b
             | | |   name: 62 00 |b.| [size 2]
             +-o (no name)
            """)
    }
}

@Suite struct Paths {
    let root: DeviceTreeNode

    init() throws {
        root = try #require(try read(sample).root())
    }

    @Test func visitsParentsFirst() {
        var paths: [String] = []
        let stopped = root.iterateChildrenRecursively { paths.append($0.description); return false }
        #expect(!stopped)
        #expect(paths == [
            "/device-tree", "/device-tree/chosen", "/device-tree/cpus", "/device-tree/cpus/cpu0",
            "/device-tree/cpus/cpu1",
        ])
    }

    @Test func trueStops() {
        var visited: [String?] = []
        let stopped = root.iterateChildrenRecursively {
            visited.append($0[0].name)
            return $0[0].name == "cpus"
        }
        #expect(stopped)
        #expect(visited == ["device-tree", "chosen", "cpus"])
    }

    @Test func order() throws {
        var found: DeviceTreeNodePath?
        root.child(named: "cpus")?.iterateChildrenRecursively { found = $0; return $0.count() == 2 }
        let path = try #require(found)
        #expect(path[0].name == "cpu0")
        #expect(path[1].name == "cpus")
        #expect(path.map(\.name) == ["cpu0", "cpus"])
        var iterator = path.makeIterator()
        #expect(iterator.count == 2)
        _ = iterator.next()
        #expect(iterator.index == 1)
        for index in [2, -1] {
            iterator.index = index
            #expect(iterator.next() == nil)
        }
    }

    @Test func lookup() throws {
        let tree = try read(sample)
        #expect(tree.node(at: "/") == tree.root())
        #expect(tree.node(at: "/cpus/cpu1/")?.name == "cpu1")
        for path in ["", "cpus", "//", "/cpus//cpu1", "/cpus/cpu", "/cpus/cpu1//"] {
            #expect(tree.node(at: path) == nil, "\(path)")
        }
        #expect(tree.node(withHandle: 7)?.name == "cpu0")
        #expect(tree.node(withHandle: 8) == nil)
    }
}

@Suite struct Representation {
    @Test func coding() throws {
        let tree = try read(.init(root: .init(name: "r", properties: [.init(name: "e")], children: [
            .init(name: "x"),
        ])))
        let node = try #require(tree.root())
        let representation = try #require(DeviceTreeNodeRepresentation(from: node))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try encoder.encode(representation)
        #expect(String(decoding: json, as: UTF8.self) == """
            {"children":[{"children":[],"properties":{"name":[120,0]}}],\
            "properties":{"e":[],"name":[114,0]}}
            """)
        #expect(try JSONDecoder().decode(DeviceTreeNodeRepresentation.self, from: json)
            == representation)
    }

    @Test func equalNamesHaveNone() throws {
        let twice = EditableDeviceTree.Node(properties: [.init(name: "a"), .init(name: "a")])
        for root in [twice, .init(children: [twice])] {
            let node = try #require(try read(.init(root: root)).root())
            #expect(DeviceTreeNodeRepresentation(from: node) == nil)
        }
    }
}

#if os(macOS)
/// The machine's tree contains private data, so nothing here can show a part of it.
@Test func runningMachine() throws {
    let tree = try #require(DeviceTree.fromRegistry())
    let hasNodes = tree.root()?.children().contains { _ in true } == true
    #expect(hasNodes)
    let hasModel = tree.root()?.property(named: "compatible")?.strings?.isEmpty == false
    #expect(hasModel)
    let hasProcessors = tree.node(at: "/cpus")?.children().contains { _ in true } == true
    #expect(hasProcessors)
}
#endif
