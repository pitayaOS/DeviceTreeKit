// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

import DeviceTreeKit
import Testing

/// A small tree with the format's features: names in any position, lengths that need padding,
/// a placeholder, an empty value, and nested nodes.
let sample = EditableDeviceTree(root: .init(
    properties: [
        .init(name: "compatible", strings: ["Example1,1", "Example"]),
        .init(name: "name", string: "device-tree"),
        .init(name: "#address-cells", integer: 2 as UInt32),
        .init(name: "serial-number", bytes: Array("syscfg/Test\0".utf8), isPlaceholder: true),
    ],
    children: [
        .init(name: "chosen", properties: [.init(name: "empty")]),
        .init(name: "cpus", children: [
            .init(name: "cpu0", properties: [
                .init(name: "AAPL,phandle", integer: 7 as UInt32),
                .init(name: "reg", integers: [0x1_0000_0002, 3] as [UInt64]),
            ]),
            .init(name: "cpu1", properties: [.init(name: "odd", bytes: [1, 2, 3, 4, 5])]),
        ]),
    ]))

@Suite struct BinaryFormat {
    @Test func layout() throws {
        let tree = EditableDeviceTree(root: .init(
            properties: [.init(name: "ab", bytes: [1, 2, 3, 4, 5], isPlaceholder: true)],
            children: [.init()]))
        var expected: [UInt8] = [1, 0, 0, 0, 1, 0, 0, 0]
        expected += Array("ab".utf8) + Array(repeating: 0, count: 30)
        expected += [5, 0, 0, 0x80, 1, 2, 3, 4, 5, 0, 0, 0]
        expected += [0, 0, 0, 0, 0, 0, 0, 0]
        #expect(try tree.serialized() == expected)
        #expect(try EditableDeviceTree(parsing: expected) == tree)
    }

    @Test func roundTrip() throws {
        #expect(try EditableDeviceTree(parsing: sample.serialized()) == sample)
    }

    @Test func everyCutIsAnError() throws {
        let data = try sample.serialized()
        for count in 0..<data.count {
            #expect(throws: DeviceTree.ParsingError.self) {
                try EditableDeviceTree(parsing: data.prefix(count))
            }
        }
    }

    /// Whatever the change, the data is either refused or given back unchanged.
    @Test func changedBytes() throws {
        let data = try sample.serialized()
        for offset in data.indices {
            for value: UInt8 in [0, 1, 0x7f, 0x80, 0xff, data[offset] ^ 1, data[offset] &+ 4] {
                var changed = data
                changed[offset] = value
                guard let tree = try? EditableDeviceTree(parsing: changed) else { continue }
                #expect(try tree.serialized() == changed)
            }
        }
    }

    @Test func errorsNameTheOffset() {
        typealias Failure = DeviceTree.ParsingError
        let name = Array("ab".utf8) + Array(repeating: 0 as UInt8, count: 30)
        func error(_ data: [UInt8]) -> Failure? {
            #expect(throws: Failure.self) { try EditableDeviceTree(parsing: data) }
        }
        #expect(error([]) == Failure(reason: .truncatedNode, offset: 0))
        #expect(error([0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0])
            == Failure(reason: .tooManyProperties(0xffff_ffff), offset: 0))
        #expect(error([0, 0, 0, 0, 0xff, 0xff, 0xff, 0xff])
            == Failure(reason: .tooManyChildren(0xffff_ffff), offset: 4))
        #expect(error([1, 0, 0, 0, 0, 0, 0, 0] + name + [0xff, 0xff, 0xff, 0xff])
            == Failure(reason: .truncatedValue(length: 0x7fff_ffff), offset: 40))
        #expect(error([1, 0, 0, 0, 1, 0, 0, 0] + name + [0, 0, 0, 0])
            == Failure(reason: .tooManyChildren(1), offset: 4))
        #expect(error([2, 0, 0, 0, 0, 0, 0, 0] + name + [36, 0, 0, 0] + Array(repeating: 0, count: 36))
            == Failure(reason: .truncatedProperty, offset: 80))
        #expect(error([1, 0, 0, 0, 0, 0, 0, 0] + Array(repeating: 0x61, count: 36))
            == Failure(reason: .unterminatedName, offset: 8))
        #expect(error([1, 0, 0, 0, 0, 0, 0, 0, 0xff] + Array(repeating: 0, count: 35))
            == Failure(reason: .invalidName, offset: 8))
    }

    @Test func errorTexts() {
        let parsing = DeviceTree.ParsingError(reason: .bytesAfterTree(count: 3528), offset: 0x238)
        #expect("\(parsing)" == "offset 0x238: 3528 more bytes after the tree")
        let writing = EditableDeviceTree.SerializationError.valueTooLong(property: "a", length: 9)
        #expect("\(writing)" == "the value of \"a\" is too long (9 bytes)")
    }

    @Test func meaninglessBytes() throws {
        typealias Failure = DeviceTree.ParsingError
        let tree = EditableDeviceTree(root: .init(properties: [.init(name: "ab", bytes: [1])]))
        var data = try tree.serialized()
        data[8 + 5] = 9
        data[8 + 36 + 2] = 9
        data += [0, 0, 0]
        #expect(throws: Failure(reason: .bytesAfterName, offset: 13)) {
            try EditableDeviceTree(parsing: data)
        }
        var tolerated: [Failure] = []
        #expect(try EditableDeviceTree(parsing: data, tolerating: { tolerated.append($0) }) == tree)
        #expect(tolerated == [
            Failure(reason: .bytesAfterName, offset: 13),
            Failure(reason: .nonzeroPadding, offset: 46),
            Failure(reason: .bytesAfterTree(count: 3), offset: 48),
        ])
    }

    @Test func otherErrorsAreNotTolerated() throws {
        var data = try EditableDeviceTree(root: .init(properties: [.init(name: "ab")])).serialized()
        data[8] = 0xff
        data += [1]
        var tolerated = 0
        #expect(throws: DeviceTree.ParsingError(reason: .invalidName, offset: 8)) {
            try EditableDeviceTree(parsing: data, tolerating: { _ in tolerated += 1 })
        }
        #expect(tolerated == 0)
    }

    @Test func depthLimit() throws {
        func chain(_ depth: Int) -> EditableDeviceTree {
            var node = EditableDeviceTree.Node()
            for _ in 0..<depth { node = .init(children: [node]) }
            return EditableDeviceTree(root: node)
        }
        let deepest = chain(DeviceTree.maximumDepth)
        let data = try deepest.serialized()
        #expect(try EditableDeviceTree(parsing: data) == deepest)
        #expect(throws: EditableDeviceTree.SerializationError.nestedTooDeeply) {
            try chain(DeviceTree.maximumDepth + 1).serialized()
        }
        let level: [UInt8] = [0, 0, 0, 0, 1, 0, 0, 0]
        let endless = Array(repeatElement(level, count: 100_000).joined())
        #expect(throws: DeviceTree.ParsingError(
            reason: .nestedTooDeeply, offset: 8 * (DeviceTree.maximumDepth + 1))
        ) {
            try EditableDeviceTree(parsing: endless)
        }
    }

    @Test func namesThatDoNotFit() {
        func serialize(_ name: String) throws {
            _ = try EditableDeviceTree(root: .init(properties: [.init(name: name)])).serialized()
        }
        let longest = String(repeating: "x", count: 31)
        #expect(throws: Never.self) { try serialize(longest) }
        #expect(throws: EditableDeviceTree.SerializationError.propertyNameTooLong(longest + "x")) {
            try serialize(longest + "x")
        }
        #expect(throws: EditableDeviceTree.SerializationError.propertyNameContainsNUL("a\0b")) {
            try serialize("a\0b")
        }
    }
}

@Suite struct Access {
    @Test func values() {
        let root = sample.root
        #expect(root["compatible"]?.strings == ["Example1,1", "Example"])
        #expect(root["compatible"]?.string == nil)
        #expect(root["#address-cells"]?.integer(as: UInt32.self) == 2)
        #expect(root["#address-cells"]?.integer(as: UInt64.self) == nil)
        #expect(root["serial-number"]?.isPlaceholder == true)
        let reg = sample.node(at: "/cpus/cpu0")?["reg"]
        #expect(reg?.integers(as: UInt64.self) == [0x1_0000_0002, 3])
        #expect(reg?.integers(as: UInt32.self) == [2, 1, 3, 0])
        #expect(EditableDeviceTree.Property(name: "a", integer: -2 as Int16).integer(as: Int16.self) == -2)
        #expect(EditableDeviceTree.Property(name: "a").strings == nil)
        #expect(EditableDeviceTree.Property(name: "a", bytes: [0xff, 0]).strings == nil)
        #expect(EditableDeviceTree.Property(name: "a", bytes: [0, 0]).strings == ["", ""])
    }

    @Test func paths() {
        #expect(sample.node(at: "/") == sample.root)
        #expect(sample.node(at: "/cpus/cpu1")?.name == "cpu1")
        #expect(sample.node(at: "/cpus/cpu1/")?.name == "cpu1")
        for path in ["", "cpus", "//", "/cpus//cpu1", "/cpus/cpu", "/cpus/cpu1//"] {
            #expect(sample.node(at: path) == nil, "\(path)")
        }
        #expect(sample.node(withHandle: 7)?.name == "cpu0")
        #expect(sample.node(withHandle: 8) == nil)
    }

    @Test func changes() {
        var node = sample.root
        node.name = "other"
        #expect(node.properties[1] == .init(name: "name", string: "other"))
        node["#address-cells"] = nil
        node["new"] = .init(name: "new")
        #expect(node.properties.map(\.name) == ["compatible", "name", "serial-number", "new"])
        #expect(sample.root.name == "device-tree")

        node["new"] = .init(name: "new", bytes: [1])
        #expect(node.properties.last == .init(name: "new", bytes: [1]))
        node.name = nil
        #expect(node.properties.map(\.name) == ["compatible", "serial-number", "new"])
        node.name = "again"
        #expect(node.properties.first == .init(name: "name", string: "again"))
    }
}
