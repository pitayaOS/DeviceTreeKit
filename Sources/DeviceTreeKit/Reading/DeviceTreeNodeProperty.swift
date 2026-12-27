// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A named value of a ``DeviceTreeNode``.
///
/// ``name`` and ``data`` point into the tree's memory. They are valid as long as this property, or
/// anything else from the same tree, exists; use `withExtendedLifetime` to make sure of that. The
/// other members return copies.
public struct DeviceTreeNodeProperty {
    /// The name with its terminating NUL.
    public let name: UnsafeBufferPointer<CChar>

    /// The value without the padding that follows it.
    public let data: UnsafeRawBufferPointer

    /// Whether the value only describes what the boot loader is to put in its place.
    ///
    /// Trees in firmware files have such properties, for instance for serial numbers. A tree that a
    /// boot loader has completed has none.
    public let isPlaceholder: Bool

    /// Keeps `name` and `data` valid, unless the caller has provided them.
    let owner: TreeStorage?

    /// Creates a property from memory that the caller keeps valid. The name ends with a NUL.
    public init(name: UnsafeBufferPointer<CChar>, data: UnsafeRawBufferPointer) {
        self.name = name
        self.data = data
        isPlaceholder = false
        owner = nil
    }

    /// The property at an offset where one has been found. The caller keeps the memory valid for the
    /// duration of the call, and the owner does so afterwards.
    init(bytes: UnsafeRawBufferPointer, offset: Int, owner: TreeStorage?) {
        let field = bytes[offset..<offset + Layout.propertyNameSize]
        let nameEnd = field.firstIndex(of: 0) ?? field.endIndex - 1
        name = UnsafeRawBufferPointer(rebasing: field[...nameEnd]).assumingMemoryBound(to: CChar.self)

        let length = bytes.integer(at: offset + Layout.propertyNameSize)
        let start = offset + Layout.propertyHeaderSize
        let end = start + Int(length & ~Layout.placeholderFlag)
        data = UnsafeRawBufferPointer(rebasing: bytes[start..<end])
        isPlaceholder = length & Layout.placeholderFlag != 0
        self.owner = owner
    }

    /// The name as a string. Invalid UTF-8 is replaced.
    public func nameString() -> String {
        String(decoding: nameBytes, as: UTF8.self)
    }

    /// The name up to its first NUL.
    var nameBytes: [UInt8] {
        withExtendedLifetime(owner) { Array(UnsafeRawBufferPointer(name).prefix { $0 != 0 }) }
    }

    /// A copy of the value.
    public var bytes: [UInt8] {
        withExtendedLifetime(owner) { Array(data) }
    }

    /// The value as one string, or `nil` if it is not valid UTF-8 with a single NUL at its end.
    public var string: String? {
        bytes.asString
    }

    /// The value as a list of strings, or `nil` if it is empty, does not end with a NUL, or is
    /// not valid UTF-8.
    public var strings: [String]? {
        bytes.asStrings
    }

    /// The value as one little-endian integer, or `nil` if its length is not that of the type.
    public func integer<Integer: FixedWidthInteger>(as type: Integer.Type = Integer.self) -> Integer? {
        bytes.asInteger(type)
    }

    /// The value as little-endian integers, or `nil` if its length is not a multiple of the
    /// type's.
    public func integers<Integer: FixedWidthInteger>(as type: Integer.Type = Integer.self) -> [Integer]? {
        bytes.asIntegers(type)
    }
}

extension DeviceTreeNodeProperty: CustomStringConvertible, CustomDebugStringConvertible {
    /// The name, the value in hexadecimal and as ASCII, and its size.
    ///
    /// Of a value with more than 24 bytes, only the first and the last 8 are shown.
    public var description: String {
        let bytes = bytes
        let parts = bytes.count > 24 ? [bytes.prefix(8), bytes.suffix(8)] : [bytes[...]]
        let hexadecimal = parts.map { part in
            part.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined(separator: " ")
        }
        let text = parts.map { part in
            String(decoding: part.map { 0x20...0x7e ~= $0 ? $0 : UInt8(ascii: ".") }, as: UTF8.self)
        }
        return "\(nameString().printable): \(hexadecimal.joined(separator: "..."))"
            + " |\(text.joined(separator: "..."))| [size \(bytes.count)]"
    }

    public var debugDescription: String {
        description
    }
}

/// The properties of a node.
public struct DeviceTreeNodeProperties: Sequence, Sendable {
    public let node: DeviceTreeNode

    public init(node: DeviceTreeNode) {
        self.node = node
    }

    public func makeIterator() -> DeviceTreeNodePropertyIterator {
        DeviceTreeNodePropertyIterator(properties: self)
    }

    public var underestimatedCount: Int {
        node.record.header.propertyCount
    }

    /// The value of the first property with the given name.
    ///
    /// The result does not keep the tree in memory: it is valid only as long as the tree, or
    /// something else from it, exists. ``DeviceTreeNodeProperty/bytes`` returns a copy instead.
    public subscript(name: UnsafePointer<CChar>) -> UnsafeRawBufferPointer? {
        node.property(named: nameBytes(name))?.data
    }
}

/// Goes through the properties of a node.
public struct DeviceTreeNodePropertyIterator: IteratorProtocol {
    /// Keeps the memory valid that ``wrapped`` points to, unless the caller has replaced it.
    private let owner: TreeStorage

    /// The position, or `nil` if there is nothing to go through.
    ///
    /// Whoever sets a position in other memory has to keep that memory valid.
    public var wrapped: device_tree_node_property_iterator?

    public init(properties: DeviceTreeNodeProperties) {
        owner = properties.node.storage
        if owner.isIntact {
            wrapped = .init(node: properties.node.wrapped, index: 0, offset: Layout.nodeHeaderSize)
        }
    }

    public mutating func next() -> DeviceTreeNodeProperty? {
        withExtendedLifetime(owner) {
            guard var position = wrapped, let property = position.property(owner: owner) else {
                return nil
            }
            _ = __swift_device_tree_node_property_iterator_next(&position)
            wrapped = position
            return property
        }
    }
}
