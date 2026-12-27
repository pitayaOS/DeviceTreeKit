// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

/// A copy of a node and everything below it, for encoding.
///
/// It loses the order of the properties and which of them are placeholders.
public struct DeviceTreeNodeRepresentation: Codable, Equatable, Sendable {
    /// The values of the properties by name.
    public let properties: [String: [UInt8]]

    public let children: [DeviceTreeNodeRepresentation]

    /// Copies a node, or returns `nil` if it or a node below it has two properties of the same name.
    public init?(from node: DeviceTreeNode) {
        var properties: [String: [UInt8]] = [:]
        for property in node.properties() {
            guard properties.updateValue(property.bytes, forKey: property.nameString()) == nil else {
                return nil
            }
        }
        var children: [DeviceTreeNodeRepresentation] = []
        for child in node.children() {
            guard let child = DeviceTreeNodeRepresentation(from: child) else { return nil }
            children.append(child)
        }
        self.properties = properties
        self.children = children
    }
}
