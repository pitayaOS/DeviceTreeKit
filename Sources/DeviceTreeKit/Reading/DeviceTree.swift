// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A device tree in the binary format that Apple's boot loader hands to the kernel, for reading.
///
/// The tree, and every node and property taken from it, keeps the tree's bytes in memory. To build
/// or change a tree, use ``EditableDeviceTree``.
public struct DeviceTree: Sendable {
    let storage: TreeStorage

    init(storage: TreeStorage) {
        self.storage = storage
    }

    /// Reads a tree from a copy of the data, or returns `nil` if the data is not a tree.
    ///
    /// ``init(parsing:)`` does the same and says what is wrong.
    public init?(data: UnsafeRawBufferPointer) {
        guard let tree = try? DeviceTree(parsing: data) else { return nil }
        self = tree
    }

    /// Reads a tree from a copy of the data.
    ///
    /// Bytes that have no meaning in the format are accepted: those after a property's name, in
    /// the padding and after the tree. Names of properties need not be valid UTF-8.
    public init(parsing data: some Sequence<UInt8>) throws(ParsingError) {
        storage = try TreeStorage(copying: data) { _ in }
    }

    /// The node that contains all others. A tree always has one.
    public func root() -> DeviceTreeNode? {
        DeviceTreeNode(storage: storage, index: 0)
    }

    /// The data that the tree was read from.
    public var bytes: [UInt8] {
        withExtendedLifetime(storage) { Array(storage.bytes) }
    }

    /// Finds a node by its path from the root, such as `/cpus/cpu0`. `/` is the root itself.
    ///
    /// Each part has to equal a node's whole name. Of several nodes with the same name, the first
    /// is taken. The result is `nil` for a path that does not start with `/`.
    public func node(at path: String) -> DeviceTreeNode? {
        guard path.utf8.first == UInt8(ascii: "/") else { return nil }
        let relative = path.dropFirst()
        return relative.isEmpty ? root() : root()?.descendant(at: String(relative))
    }

    /// Finds the first node, parents before children, whose `AAPL,phandle` has the given value.
    public func node(withHandle handle: UInt32) -> DeviceTreeNode? {
        storage.nodes.indices.lazy
            .map { DeviceTreeNode(storage: storage, index: $0) }
            .first { $0.handle == handle }
    }
}
