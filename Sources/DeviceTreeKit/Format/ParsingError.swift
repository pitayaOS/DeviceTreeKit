// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

extension DeviceTree {
    /// A place where data is not a well-formed tree.
    public struct ParsingError: Error, Hashable, Sendable {
        /// What is wrong.
        public enum Reason: Hashable, Sendable {
            /// The data ends within a node's counts.
            case truncatedNode
            /// The data ends within a property's name or length.
            case truncatedProperty
            /// The node claims more properties than the rest of the data can hold.
            case tooManyProperties(UInt32)
            /// The node claims more children than the rest of the data can hold.
            case tooManyChildren(UInt32)
            /// The value and its padding would go past the end of the data.
            case truncatedValue(length: Int)
            /// The property's name has no terminating NUL.
            case unterminatedName
            /// The property's name is not valid UTF-8.
            case invalidName
            /// The node is nested deeper than ``DeviceTree/maximumDepth``.
            case nestedTooDeeply
            /// There are nonzero bytes between the end of a property's name and its length.
            case bytesAfterName
            /// The padding after a property's value is not zero.
            case nonzeroPadding
            /// There is more data after the tree.
            case bytesAfterTree(count: Int)
        }

        public var reason: Reason

        /// The distance in bytes from the start of the data.
        public var offset: Int

        /// Creates an error from its parts.
        public init(reason: Reason, offset: Int) {
            self.reason = reason
            self.offset = offset
        }
    }
}

extension DeviceTree.ParsingError.Reason {
    /// Whether the bytes in question have no meaning, so that a tree can be read without them.
    var isHarmless: Bool {
        switch self {
        case .bytesAfterName, .nonzeroPadding, .bytesAfterTree: true
        default: false
        }
    }
}

extension DeviceTree.ParsingError: CustomStringConvertible {
    public var description: String {
        "offset 0x\(String(offset, radix: 16)): \(reason)"
    }
}

extension DeviceTree.ParsingError.Reason: CustomStringConvertible {
    public var description: String {
        switch self {
        case .truncatedNode: "the data ends within a node"
        case .truncatedProperty: "the data ends within a property"
        case .tooManyProperties(let count): "\(count) properties do not fit into the data"
        case .tooManyChildren(let count): "\(count) child nodes do not fit into the data"
        case .truncatedValue(let length): "a value of \(length) bytes goes past the end of the data"
        case .unterminatedName: "a property name has no end"
        case .invalidName: "a property name is not valid UTF-8"
        case .nestedTooDeeply: "nodes are nested deeper than \(DeviceTree.maximumDepth) levels"
        case .bytesAfterName: "nonzero bytes after a property name"
        case .nonzeroPadding: "nonzero padding after a value"
        case .bytesAfterTree(let count): "\(count) more bytes after the tree"
        }
    }
}
