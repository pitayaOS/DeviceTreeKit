// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

import DeviceTreeKit
import Foundation
import Testing

/// Files outside the repository, named in `DEVICETREEKIT_TEST_FILES` with `:` between them.
///
/// Messages give only a file's position in the list and never its contents, which may be private.
private let localFiles = (ProcessInfo.processInfo.environment["DEVICETREEKIT_TEST_FILES"] ?? "")
    .split(separator: ":").map(String.init)

@Test(.enabled(if: !localFiles.isEmpty), arguments: localFiles.indices)
func localFile(index: Int) throws {
    // The error of a failed read would contain the path.
    let contents = try? Data(contentsOf: URL(filePath: localFiles[index]))
    let data = [UInt8](try #require(contents, "the file cannot be read"))
    let editable = try EditableDeviceTree(parsing: data)
    let isWrittenBack = try editable.serialized() == data
    #expect(isWrittenBack)

    var nodes: [DeviceTreeNode] = []
    try DeviceTree(parsing: data).root()?.iterateChildrenRecursively { nodes.append($0[0]); return false }
    func check(_ node: EditableDeviceTree.Node, _ position: inout Int) -> Bool {
        guard position < nodes.count else { return false }
        let other = nodes[position]
        position += 1
        let isEqual = node.properties.map(\.name) == other.properties().map { $0.nameString() }
            && node.properties.map(\.bytes) == other.properties().map(\.bytes)
            && node.properties.map(\.isPlaceholder) == other.properties().map(\.isPlaceholder)
        return isEqual && node.children.allSatisfy { check($0, &position) }
    }
    var position = 0
    let isReadAlike = check(editable.root, &position) && position == nodes.count
    #expect(isReadAlike)
}
