// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

// The format, all integers little-endian and 32 bits wide:
//
//   node      number of properties, number of children, the properties, the children
//   property  name (32 bytes, NUL-terminated), length, value, padding to a multiple of 4
//
// The top bit of a length marks a placeholder and is not part of the length.

enum Layout {
    static let nodeHeaderSize = 8
    static let propertyNameSize = 32
    static let propertyHeaderSize = 36
    static let placeholderFlag: UInt32 = 0x8000_0000

    static func paddingSize(forLength length: Int) -> Int {
        (4 - length % 4) % 4
    }
}

extension DeviceTree {
    /// The deepest nesting that is read or written. The root is at depth 0.
    public static let maximumDepth = 128

    /// The longest property name, in UTF-8 bytes.
    public static let maximumPropertyNameLength = 31

    /// The longest property value, in bytes. The length field's top bit is a flag.
    public static let maximumValueLength = 0x7fff_ffff
}
