// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

extension EditableDeviceTree.Property {
    /// Creates a property that holds one string and its terminating NUL.
    public init(name: String, string: String) {
        self.init(name: name, strings: CollectionOfOne(string))
    }

    /// Creates a property that holds strings, each with a terminating NUL.
    public init(name: String, strings: some Sequence<String>) {
        var bytes: [UInt8] = []
        for string in strings {
            bytes.append(contentsOf: string.utf8)
            bytes.append(0)
        }
        self.init(name: name, bytes: bytes)
    }

    /// Creates a property that holds one little-endian integer.
    public init(name: String, integer: some FixedWidthInteger) {
        self.init(name: name, integers: CollectionOfOne(integer))
    }

    /// Creates a property that holds little-endian integers.
    public init<Integer: FixedWidthInteger>(name: String, integers: some Sequence<Integer>) {
        var bytes: [UInt8] = []
        for integer in integers {
            bytes.append(littleEndian: integer)
        }
        self.init(name: name, bytes: bytes)
    }

    /// The value as one string, or `nil` if it is not valid UTF-8 with a single NUL at its end.
    public var string: String? {
        bytes.asString
    }

    /// The value as a list of strings, or `nil` if it is empty, does not end with a NUL, or is
    /// not valid UTF-8.
    public var strings: [String]? {
        bytes.asStrings
    }

    /// The value as one little-endian integer, or `nil` if its length is not that of the type.
    public func integer<Integer: FixedWidthInteger>(as type: Integer.Type = Integer.self) -> Integer? {
        bytes.asInteger(type)
    }

    /// The value as little-endian integers, or `nil` if its length is not a multiple of the
    /// type's.
    public func integers<Integer: FixedWidthInteger>(as type: Integer.Type = Integer.self) -> [Integer]? {
        bytes.asIntegers(type)
    }
}
