// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A device tree that can be built, changed and written.
///
/// A tree is a value: copies are independent, and changing one never affects another. To only read
/// a tree, use ``DeviceTree``.
///
///     var tree = try EditableDeviceTree(parsing: bytes)
///     let model = tree.root["model"]?.string
///     tree.root["model"] = .init(name: "model", string: "Example1,1")
///     let changed = try tree.serialized()
public struct EditableDeviceTree: Hashable, Sendable {
    /// The node that contains all others.
    public var root: Node

    /// Creates a tree from its root node.
    public init(root: Node) {
        self.root = root
    }
}

extension EditableDeviceTree {
    /// A node: an ordered list of properties and an ordered list of child nodes.
    public struct Node: Hashable, Sendable {
        /// The properties, in file order. The format does not forbid equal names.
        public var properties: [Property]

        /// The child nodes, in file order.
        public var children: [Node]

        /// Creates a node from its contents. The name, if any, is one of the properties.
        public init(properties: [Property] = [], children: [Node] = []) {
            self.properties = properties
            self.children = children
        }

        /// Creates a node whose first property is its name.
        public init(name: String, properties: [Property] = [], children: [Node] = []) {
            self.init(
                properties: [Property(name: "name", string: name)] + properties,
                children: children)
        }
    }

    /// A named value.
    public struct Property: Hashable, Sendable {
        /// The name, at most ``DeviceTree/maximumPropertyNameLength`` bytes.
        public var name: String

        /// The value as it is stored, without the padding that follows it.
        public var bytes: [UInt8]

        /// Whether the value only describes what the boot loader is to put in its place.
        ///
        /// Trees in firmware files have such properties, for instance for serial numbers. A tree
        /// that a boot loader has completed has none.
        public var isPlaceholder: Bool

        /// Creates a property from the bytes of its value.
        public init(name: String, bytes: [UInt8] = [], isPlaceholder: Bool = false) {
            self.name = name
            self.bytes = bytes
            self.isPlaceholder = isPlaceholder
        }

        /// Properties are equal if they are written alike, so names are compared by their bytes.
        public static func == (a: Property, b: Property) -> Bool {
            isSameName(a.name, b.name) && a.bytes == b.bytes && a.isPlaceholder == b.isPlaceholder
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(Array(name.utf8))
            hasher.combine(bytes)
            hasher.combine(isPlaceholder)
        }
    }
}
