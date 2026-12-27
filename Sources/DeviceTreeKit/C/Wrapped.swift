// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

@_exported import CDeviceTreeKit

extension DeviceTree {
    /// The tree's own copy of the data. It is valid only as long as something from the tree exists.
    public var wrapped: device_tree {
        device_tree(base: storage.bytes.baseAddress, size: storage.bytes.count)
    }
}

extension DeviceTreeNode {
    /// The node's place in memory. It is valid only as long as something from the tree exists.
    public var wrapped: device_tree_node {
        // The size that a caller has given for a node stays as it is.
        let isGiven = !storage.ownsBytes && index == 0
        return device_tree_node(
            base: id, size: isGiven ? storage.bytes.count : storage.size(ofNodeAt: index))
    }

    /// Creates a node from its place in memory, which the caller keeps valid and unchanged as long as
    /// anything taken from the node exists.
    ///
    /// The node and everything below it are checked. If something is wrong, the result has no name,
    /// no properties and no children, like an empty node. To tell them apart, call
    /// ``__swift_device_tree_root(_:_:)`` for the same memory first: it returns `false` if something is
    /// wrong.
    public init(nodeData: device_tree_node) {
        self.init(storage: TreeStorage(borrowing: nodeData.bytes), index: 0)
    }
}

extension device_tree_node {
    /// The node's memory. It is empty if the size makes no sense.
    var bytes: UnsafeRawBufferPointer {
        UnsafeRawBufferPointer(start: base, count: base == nil ? 0 : max(size, 0))
    }

    /// The numbers of properties and of children, or `nil` if the memory is too small for them.
    var counts: (properties: Int, children: Int)? {
        let bytes = bytes
        guard bytes.count >= Layout.nodeHeaderSize else { return nil }
        return (Int(clamping: bytes.integer(at: 0)), Int(clamping: bytes.integer(at: 4)))
    }
}

extension device_tree_node_children_iterator {
    /// The memory from the child at this position on, or `nil` at the end or outside of the node.
    var childBytes: UnsafeRawBufferPointer? {
        let bytes = node.bytes
        guard let counts = node.counts, (0..<counts.children).contains(index),
            (0...bytes.count - Layout.nodeHeaderSize).contains(offset)
        else { return nil }
        return UnsafeRawBufferPointer(rebasing: bytes[offset...])
    }
}

extension device_tree_node_property_iterator {
    /// The property at this position, or `nil` at the end or if there is no valid one.
    func property(owner: TreeStorage?) -> DeviceTreeNodeProperty? {
        endOfProperty.map { _ in
            DeviceTreeNodeProperty(bytes: node.bytes, offset: offset, owner: owner)
        }
    }

    /// The offset after the property at this position.
    var endOfProperty: Int? {
        let bytes = node.bytes
        guard let counts = node.counts, (0..<counts.properties).contains(index),
            (0...bytes.count).contains(offset)
        else { return nil }
        return try? bytes.endOfProperty(at: offset) { _ in }
    }
}
