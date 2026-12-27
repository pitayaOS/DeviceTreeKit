// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

extension EditableDeviceTree {
    /// A reason why a tree has no binary form.
    public enum SerializationError: Error, Hashable, Sendable {
        /// The property's name is longer than ``DeviceTree/maximumPropertyNameLength``.
        case propertyNameTooLong(String)
        /// The property's name contains a NUL.
        case propertyNameContainsNUL(String)
        /// The named property's value is longer than ``DeviceTree/maximumValueLength``.
        case valueTooLong(property: String, length: Int)
        /// Nodes are nested deeper than ``DeviceTree/maximumDepth``.
        case nestedTooDeeply
    }

    /// The tree in its binary form.
    public func serialized() throws(SerializationError) -> [UInt8] {
        var output: [UInt8] = []
        try root.serialize(into: &output, depth: 0)
        return output
    }
}

extension EditableDeviceTree.Node {
    fileprivate func serialize(
        into output: inout [UInt8],
        depth: Int
    ) throws(EditableDeviceTree.SerializationError) {
        guard depth <= DeviceTree.maximumDepth else { throw .nestedTooDeeply }
        output.append(littleEndian: UInt32(properties.count))
        output.append(littleEndian: UInt32(children.count))
        for property in properties {
            try property.serialize(into: &output)
        }
        for child in children {
            try child.serialize(into: &output, depth: depth + 1)
        }
    }
}

extension EditableDeviceTree.Property {
    fileprivate func serialize(into output: inout [UInt8]) throws(EditableDeviceTree.SerializationError) {
        let nameLength = name.utf8.count
        guard nameLength <= DeviceTree.maximumPropertyNameLength else {
            throw .propertyNameTooLong(name)
        }
        guard !name.utf8.contains(0) else { throw .propertyNameContainsNUL(name) }
        guard bytes.count <= DeviceTree.maximumValueLength else {
            throw .valueTooLong(property: name, length: bytes.count)
        }
        output.append(contentsOf: name.utf8)
        output.append(contentsOf: repeatElement(0, count: Layout.propertyNameSize - nameLength))
        let flag = isPlaceholder ? Layout.placeholderFlag : 0
        output.append(littleEndian: UInt32(bytes.count) | flag)
        output.append(contentsOf: bytes)
        output.append(contentsOf: repeatElement(0, count: Layout.paddingSize(forLength: bytes.count)))
    }
}

extension EditableDeviceTree.SerializationError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .propertyNameTooLong(let name):
            "the property name \"\(name)\" is longer than \(DeviceTree.maximumPropertyNameLength) bytes"
        case .propertyNameContainsNUL(let name):
            "the property name \(name.debugDescription) contains a NUL"
        case .valueTooLong(let property, let length):
            "the value of \"\(property)\" is too long (\(length) bytes)"
        case .nestedTooDeeply:
            "nodes are nested deeper than \(DeviceTree.maximumDepth) levels"
        }
    }
}
