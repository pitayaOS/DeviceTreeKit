// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// Decides about a flaw that does not prevent reading: returns to go on, or throws.
typealias FlawPolicy = (DeviceTree.ParsingError) throws(DeviceTree.ParsingError) -> Void

/// The beginning of a node, up to its first child.
struct NodeHeader {
    var propertyCount: Int
    var childCount: Int
    /// The offset of the first child, or of what follows the node if it has none.
    var end: Int
}

// Everything that reads a tree's memory first goes through these checks.
extension UnsafeRawBufferPointer {
    /// The caller has checked that four bytes are there.
    func integer(at offset: Int) -> UInt32 {
        UInt32(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt32.self))
    }

    /// Checks a node's counts and properties, but not its children.
    func nodeHeader(
        at start: Int,
        policy: FlawPolicy
    ) throws(DeviceTree.ParsingError) -> NodeHeader {
        guard count - start >= Layout.nodeHeaderSize else {
            throw .init(reason: .truncatedNode, offset: start)
        }
        let propertyCount = integer(at: start)
        let childCount = integer(at: start + 4)
        var offset = start + Layout.nodeHeaderSize

        // Checking the counts first keeps the memory in proportion to the size of the data.
        guard Int64(propertyCount) <= (count - offset) / Layout.propertyHeaderSize else {
            throw .init(reason: .tooManyProperties(propertyCount), offset: start)
        }
        for _ in 0..<propertyCount {
            offset = try endOfProperty(at: offset, policy: policy)
        }
        guard Int64(childCount) <= (count - offset) / Layout.nodeHeaderSize else {
            throw .init(reason: .tooManyChildren(childCount), offset: start + 4)
        }
        return NodeHeader(
            propertyCount: Int(propertyCount), childCount: Int(childCount), end: offset)
    }

    /// Checks a property, and returns the offset after it.
    func endOfProperty(
        at start: Int,
        policy: FlawPolicy
    ) throws(DeviceTree.ParsingError) -> Int {
        guard count - start >= Layout.propertyHeaderSize else {
            throw .init(reason: .truncatedProperty, offset: start)
        }
        let lengthOffset = start + Layout.propertyNameSize
        let field = self[start..<lengthOffset]
        guard let nameEnd = field.firstIndex(of: 0) else {
            throw .init(reason: .unterminatedName, offset: start)
        }
        if String(validUTF8: field[..<nameEnd]) == nil {
            try policy(.init(reason: .invalidName, offset: start))
        }
        if let stray = field[nameEnd...].firstIndex(where: { $0 != 0 }) {
            try policy(.init(reason: .bytesAfterName, offset: stray))
        }

        let length = Int(integer(at: lengthOffset) & ~Layout.placeholderFlag)
        let padding = Layout.paddingSize(forLength: length)
        let valueStart = start + Layout.propertyHeaderSize
        let remaining = count - valueStart
        guard length <= remaining, padding <= remaining - length else {
            throw .init(reason: .truncatedValue(length: length), offset: lengthOffset)
        }
        let valueEnd = valueStart + length
        let end = valueEnd + padding
        if let stray = self[valueEnd..<end].firstIndex(where: { $0 != 0 }) {
            try policy(.init(reason: .nonzeroPadding, offset: stray))
        }
        return end
    }
}
