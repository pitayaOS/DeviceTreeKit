// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

// Conversions between bytes and values, shared by the types for reading and for editing.

extension [UInt8] {
    /// The bytes as one string, or `nil` if they are not valid UTF-8 with a single NUL at the end.
    var asString: String? {
        guard let strings = asStrings, strings.count == 1 else { return nil }
        return strings[0]
    }

    /// The bytes as strings that each end with a NUL.
    var asStrings: [String]? {
        guard last == 0 else { return nil }
        var strings: [String] = []
        for part in dropLast().split(separator: 0, omittingEmptySubsequences: false) {
            guard let string = String(validUTF8: part) else { return nil }
            strings.append(string)
        }
        return strings
    }

    func asInteger<Integer: FixedWidthInteger>(_ type: Integer.Type) -> Integer? {
        guard count == Integer.byteCount else { return nil }
        return Integer(littleEndianBytes: self[...])
    }

    func asIntegers<Integer: FixedWidthInteger>(_ type: Integer.Type) -> [Integer]? {
        let size = Integer.byteCount
        guard count.isMultiple(of: size) else { return nil }
        return stride(from: 0, to: count, by: size).map {
            Integer(littleEndianBytes: self[$0..<$0 + size])
        }
    }

    mutating func append<Integer: FixedWidthInteger>(littleEndian integer: Integer) {
        for index in 0..<Integer.byteCount {
            append(UInt8(truncatingIfNeeded: integer >> (index * 8)))
        }
    }
}

extension FixedWidthInteger {
    static var byteCount: Int { (bitWidth + 7) / 8 }

    /// Reads exactly `byteCount` bytes.
    init(littleEndianBytes bytes: ArraySlice<UInt8>) {
        var result: Self = 0
        for (index, byte) in bytes.enumerated() {
            result |= Self(truncatingIfNeeded: byte) << (index * 8)
        }
        self = result
    }
}

extension String {
    /// Decodes bytes, and fails if they are not valid UTF-8.
    init?(validUTF8 bytes: some Collection<UInt8>) {
        // Decoding replaces what is invalid, so the bytes differ in that case only.
        let string = String(decoding: bytes, as: UTF8.self)
        guard string.utf8.elementsEqual(bytes) else { return nil }
        self = string
    }
}

/// The bytes of a C string without its terminating NUL.
func nameBytes(_ name: UnsafePointer<CChar>) -> [UInt8] {
    var length = 0
    while name[length] != 0 { length += 1 }
    return Array(UnsafeRawBufferPointer(start: name, count: length))
}

/// Whether names have the same bytes. `==` also takes composed and decomposed letters for equal.
func isSameName(_ a: String, _ b: String) -> Bool {
    a.utf8.elementsEqual(b.utf8)
}

extension String {
    /// The text with a dot for each character that could break a line or control a terminal.
    var printable: String {
        String(String.UnicodeScalarView(unicodeScalars.map { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: "."
            default: scalar
            }
        }))
    }
}

/// The parts of a relative path, or `nil` if one is empty. A single `/` at the end is allowed.
func pathComponents(_ path: some StringProtocol) -> [String]? {
    var parts = path.split(separator: "/", omittingEmptySubsequences: false)
    if parts.count > 1, parts.last?.isEmpty == true {
        parts.removeLast()
    }
    return parts.contains(where: \.isEmpty) ? nil : parts.map { String($0) }
}
