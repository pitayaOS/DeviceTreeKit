// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// The nodes from one that is being visited up to the one where the visit started.
///
/// Index 0 is the visited node, and the last index is the starting one. A path may be kept after
/// the visit.
public struct DeviceTreeNodePath: Sequence, Sendable {
    private final class Storage: Sendable {
        let nodes: [DeviceTreeNode]

        init(nodes: [DeviceTreeNode]) {
            self.nodes = nodes
        }
    }

    private let storage: Storage

    private var nodes: [DeviceTreeNode] { storage.nodes }

    init(fromStart nodes: [DeviceTreeNode]) {
        storage = Storage(nodes: nodes)
    }

    /// Creates a path from the pointer that ``wrapped`` or
    /// ``__swift_device_tree_node_iterate_recursive(_:_:_:)`` has provided, while that is valid.
    ///
    /// Pointers from Apple's framework are something else and must not be passed.
    public init(wrapped: OpaquePointer) {
        storage = Unmanaged.fromOpaque(UnsafeRawPointer(wrapped)).takeUnretainedValue()
    }

    /// A pointer that stands for this path as long as a copy of it exists.
    public var wrapped: OpaquePointer {
        OpaquePointer(Unmanaged.passUnretained(storage).toOpaque())
    }

    /// The number of nodes, which is at least 1.
    public func count() -> Int {
        nodes.count
    }

    /// The node at an index, which has to be less than ``count()``.
    public subscript(index: Int) -> DeviceTreeNode {
        nodes[nodes.count - 1 - index]
    }

    public func makeIterator() -> DeviceTreeNodePathIterator {
        DeviceTreeNodePathIterator(path: self)
    }
}

extension DeviceTreeNodePath: CustomStringConvertible, CustomDebugStringConvertible {
    /// The names from the starting node to the visited one, such as `/device-tree/cpus/cpu0`.
    public var description: String {
        nodes.map { "/" + $0.displayName }.joined()
    }

    public var debugDescription: String {
        description
    }
}

/// Goes through a path from the visited node to the starting one.
public struct DeviceTreeNodePathIterator: IteratorProtocol, Sendable {
    public let path: DeviceTreeNodePath

    /// The number of nodes in the path.
    public let count: Int

    /// The index of the node that ``next()`` returns.
    public var index = 0

    public init(path: DeviceTreeNodePath) {
        self.path = path
        count = path.count()
    }

    public mutating func next() -> DeviceTreeNode? {
        guard (0..<count).contains(index) else { return nil }
        defer { index += 1 }
        return path[index]
    }
}
