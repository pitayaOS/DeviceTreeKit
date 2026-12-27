// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A node of a ``DeviceTree``.
///
/// Nodes are equal if they are the same place in the same tree, whatever their contents.
public struct DeviceTreeNode: Sendable {
    let storage: TreeStorage
    let index: Int

    var record: TreeStorage.NodeRecord { storage.nodes[index] }

    /// The node's address: in the tree's own copy of the data, or in the caller's memory for nodes from
    /// ``init(nodeData:)``.
    public var id: UnsafeRawPointer? {
        storage.bytes.baseAddress.map { $0 + record.offset }
    }

    /// The text in the `name` property up to its first NUL, or `nil` without such a property.
    ///
    /// Invalid UTF-8 is replaced. ``EditableDeviceTree/Node/name`` is stricter.
    public var name: String? {
        property(named: "name").map { String(decoding: $0.bytes.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// The number by which other nodes refer to this one, from its `AAPL,phandle` property.
    public var handle: UInt32? {
        property(named: "AAPL,phandle")?.integer(as: UInt32.self)
    }

    /// The nodes directly below this one, in the order of the data.
    public func children() -> DeviceTreeNodeChildren {
        DeviceTreeNodeChildren(node: self)
    }

    /// The properties, in the order of the data. The format does not forbid equal names.
    public func properties() -> DeviceTreeNodeProperties {
        DeviceTreeNodeProperties(node: self)
    }

    /// The first property with the given name.
    public func property(named name: String) -> DeviceTreeNodeProperty? {
        property(named: Array(name.utf8))
    }

    func property(named name: [UInt8]) -> DeviceTreeNodeProperty? {
        properties().first { $0.nameBytes == name }
    }

    /// The first child with the given name.
    public func child(named name: String) -> DeviceTreeNode? {
        children().first { $0.name.map { isSameName($0, name) } == true }
    }

    /// Finds a node below this one by a relative path, such as `cpus/cpu0`.
    ///
    /// A single `/` at the end is allowed. The result is `nil` for an empty path or part.
    public func descendant(at path: String) -> DeviceTreeNode? {
        guard let names = pathComponents(path) else { return nil }
        var node = self
        for name in names {
            guard let child = node.child(named: name) else { return nil }
            node = child
        }
        return node
    }

    /// Visits this node and all nodes below it, parents before children.
    ///
    /// - Parameter callback: Receives the path from the visited node up to this one, and returns
    ///   `true` to stop.
    /// - Returns: Whether the callback has stopped the visit.
    @discardableResult
    public func iterateChildrenRecursively(callback: (DeviceTreeNodePath) -> Bool) -> Bool {
        visit(ancestors: [], callback: callback)
    }

    private func visit(ancestors: [DeviceTreeNode], callback: (DeviceTreeNodePath) -> Bool) -> Bool {
        let path = ancestors + [self]
        return callback(DeviceTreeNodePath(fromStart: path))
            || children().contains { $0.visit(ancestors: path, callback: callback) }
    }
}

extension DeviceTreeNode: Hashable, Identifiable {
    public static func == (a: DeviceTreeNode, b: DeviceTreeNode) -> Bool {
        a.id == b.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

extension DeviceTreeNode: CustomStringConvertible, CustomDebugStringConvertible {
    /// The name for descriptions.
    var displayName: String { name?.printable ?? "(no name)" }

    /// The name and the number of properties.
    public var description: String {
        "\(displayName) - \(record.header.propertyCount) properties"
    }

    /// The node and everything below it, with one line for each node and property.
    public var debugDescription: String {
        var below: [String] = []
        for child in children() {
            child.appendOutline(to: &below, depth: 1)
        }
        let properties = propertyLines(depth: 0).joined(separator: "\n")
        return "\(displayName)\n\(properties)\n" + below.joined(separator: "\n")
    }

    private func appendOutline(to lines: inout [String], depth: Int) {
        lines.append(" " + String(repeating: "| ", count: depth - 1) + "+-o " + displayName)
        lines += propertyLines(depth: depth)
        for child in children() {
            child.appendOutline(to: &lines, depth: depth + 1)
        }
    }

    private func propertyLines(depth: Int) -> [String] {
        let indent = " " + String(repeating: "| ", count: depth) + "|   "
        return properties().map { indent + $0.description }
    }
}

/// The nodes directly below a node.
public struct DeviceTreeNodeChildren: Sequence, Sendable {
    public let node: DeviceTreeNode

    public init(node: DeviceTreeNode) {
        self.node = node
    }

    public func makeIterator() -> DeviceTreeNodeChildrenIterator {
        DeviceTreeNodeChildrenIterator(children: self)
    }

    public var underestimatedCount: Int {
        node.record.header.childCount
    }
}

/// Goes through the nodes directly below a node.
public struct DeviceTreeNodeChildrenIterator: IteratorProtocol {
    /// Keeps the memory valid that ``wrapped`` points to, unless the caller has replaced it.
    private let owner: TreeStorage

    /// The position, or `nil` if there is nothing to go through.
    ///
    /// Whoever sets a position in other memory has to keep that memory valid.
    public var wrapped: device_tree_node_children_iterator?

    public init(children: DeviceTreeNodeChildren) {
        let node = children.node
        owner = node.storage
        if owner.isIntact {
            let record = node.record
            wrapped = .init(
                node: node.wrapped, index: 0, offset: record.header.end - record.offset)
        }
    }

    public mutating func next() -> DeviceTreeNode? {
        withExtendedLifetime(owner) {
            guard var position = wrapped, let address = position.childBytes?.baseAddress else {
                return nil
            }
            let node: DeviceTreeNode
            if let index = owner.index(ofNodeAt: address) {
                node = DeviceTreeNode(storage: owner, index: index)
            } else {
                var data = device_tree_node()
                guard __swift_device_tree_node_children_iterator_node(&position, &data) else {
                    return nil
                }
                node = DeviceTreeNode(nodeData: data)
            }
            position.index += 1
            position.offset += node.storage.size(ofNodeAt: node.index)
            wrapped = position
            return node
        }
    }
}
