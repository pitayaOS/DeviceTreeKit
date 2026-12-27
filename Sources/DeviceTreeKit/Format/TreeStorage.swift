// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A tree's bytes, and where in them its nodes are.
///
/// The initializers check every length and count, so everything else may rely on them.
final class TreeStorage: @unchecked Sendable {
    struct NodeRecord {
        var offset: Int
        var header: NodeHeader
        /// The index after that of the last node below this one.
        var end: Int
    }

    let bytes: UnsafeRawBufferPointer
    let ownsBytes: Bool

    /// All nodes, parents before children. The first one is the root.
    private(set) var nodes: [NodeRecord] = []

    /// The offset after the root and everything below it.
    private(set) var end = 0

    /// Whether the bytes are a tree. If not, there is only a root without any contents.
    private(set) var isIntact = true

    init(
        copying data: some Sequence<UInt8>,
        policy: FlawPolicy
    ) throws(DeviceTree.ParsingError) {
        let data = Array(data)
        let copy = UnsafeMutableRawBufferPointer.allocate(byteCount: data.count, alignment: 16)
        copy.copyBytes(from: data)
        bytes = UnsafeRawBufferPointer(copy)
        ownsBytes = true

        end = try addNode(at: 0, depth: 0, policy: policy)
        if end < bytes.count {
            try policy(.init(reason: .bytesAfterTree(count: bytes.count - end), offset: end))
        }
    }

    /// Uses memory that the caller keeps valid and unchanged.
    init(borrowing bytes: UnsafeRawBufferPointer) {
        self.bytes = bytes
        ownsBytes = false
        do throws(DeviceTree.ParsingError) {
            end = try addNode(at: 0, depth: 0) { _ in }
        } catch {
            isIntact = false
            nodes = [NodeRecord(
                offset: 0, header: NodeHeader(propertyCount: 0, childCount: 0, end: 0), end: 1)]
        }
    }

    deinit {
        if ownsBytes { bytes.deallocate() }
    }

    /// The offset of a property that was read from this storage.
    func offset(of property: DeviceTreeNodeProperty) -> Int {
        guard let start = bytes.baseAddress, let name = property.name.baseAddress else { return 0 }
        return UnsafeRawPointer(name) - start
    }

    /// The number of bytes of a node with everything below it.
    func size(ofNodeAt index: Int) -> Int {
        let next = nodes[index].end
        return (next < nodes.count ? nodes[next].offset : end) - nodes[index].offset
    }

    /// The index of the node that begins at an address.
    func index(ofNodeAt address: UnsafeRawPointer) -> Int? {
        guard let start = bytes.baseAddress, isIntact, address >= start, address < start + bytes.count
        else { return nil }
        let offset = address - start
        var range = nodes.indices
        while !range.isEmpty {
            let middle = range.lowerBound + range.count / 2
            if nodes[middle].offset == offset { return middle }
            range = nodes[middle].offset < offset
                ? middle + 1..<range.upperBound : range.lowerBound..<middle
        }
        return nil
    }

    /// Checks a node with everything below it, and returns the offset after it.
    private func addNode(
        at start: Int,
        depth: Int,
        policy: FlawPolicy
    ) throws(DeviceTree.ParsingError) -> Int {
        guard depth <= DeviceTree.maximumDepth else {
            throw .init(reason: .nestedTooDeeply, offset: start)
        }
        let header = try bytes.nodeHeader(at: start, policy: policy)
        let index = nodes.count
        nodes.append(NodeRecord(offset: start, header: header, end: index + 1))
        var offset = header.end
        for _ in 0..<header.childCount {
            offset = try addNode(at: offset, depth: depth + 1, policy: policy)
        }
        nodes[index].end = nodes.count
        return offset
    }
}
