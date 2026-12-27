// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

extension EditableDeviceTree {
    /// Reads a tree, and accepts only data that ``serialized()`` gives back unchanged.
    public init(parsing data: some Sequence<UInt8>) throws(DeviceTree.ParsingError) {
        let storage = try TreeStorage(copying: data) { error throws(DeviceTree.ParsingError) in
            throw error
        }
        try self.init(DeviceTree(storage: storage))
    }

    /// Reads a tree, and passes over bytes that have no meaning in the format.
    ///
    /// These are bytes after a property's name, nonzero padding, and bytes after the tree. The
    /// result does not contain them; `tolerate` is called for each place where that happens. All
    /// other errors are thrown.
    public init(
        parsing data: some Sequence<UInt8>,
        tolerating tolerate: (DeviceTree.ParsingError) -> Void
    ) throws(DeviceTree.ParsingError) {
        let storage = try TreeStorage(copying: data) { error throws(DeviceTree.ParsingError) in
            guard error.reason.isHarmless else { throw error }
            tolerate(error)
        }
        try self.init(DeviceTree(storage: storage))
    }

    /// Copies a tree so that it can be changed.
    ///
    /// The only possible error is ``DeviceTree/ParsingError/Reason/invalidName``.
    public init(_ tree: DeviceTree) throws(DeviceTree.ParsingError) {
        self.init(root: try Node(DeviceTreeNode(storage: tree.storage, index: 0)))
    }
}

extension EditableDeviceTree.Node {
    /// Copies a node with everything below it.
    ///
    /// The only possible error is ``DeviceTree/ParsingError/Reason/invalidName``.
    public init(_ node: DeviceTreeNode) throws(DeviceTree.ParsingError) {
        self.init()
        for property in node.properties() {
            guard let name = String(validUTF8: property.nameBytes) else {
                throw .init(reason: .invalidName, offset: node.storage.offset(of: property))
            }
            properties.append(.init(
                name: name, bytes: property.bytes, isPlaceholder: property.isPlaceholder))
        }
        for child in node.children() {
            children.append(try EditableDeviceTree.Node(child))
        }
    }
}

extension DeviceTree {
    /// Creates a tree for reading from an editable one.
    public init(_ tree: EditableDeviceTree) throws(EditableDeviceTree.SerializationError) {
        let bytes = try tree.serialized()
        do throws(ParsingError) {
            try self.init(parsing: bytes)
        } catch {
            preconditionFailure("a written tree cannot be read: \(error)")
        }
    }
}
