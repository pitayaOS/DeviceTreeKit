// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

extension EditableDeviceTree {
    /// Finds a node by its path from the root, such as `/cpus/cpu0`. `/` is the root itself.
    ///
    /// Each part has to equal a node's whole name. Of several nodes with the same name, the first
    /// is taken. The result is `nil` for a path that does not start with `/`.
    public func node(at path: String) -> Node? {
        guard path.utf8.first == UInt8(ascii: "/") else { return nil }
        let relative = path.dropFirst()
        return relative.isEmpty ? root : root.descendant(at: String(relative))
    }

    /// Finds the first node, parents before children, whose `AAPL,phandle` has the given value.
    public func node(withHandle handle: UInt32) -> Node? {
        root.first { $0.handle == handle }
    }
}

extension EditableDeviceTree.Node {
    /// The string in the `name` property, or `nil` if there is none or if the value is not valid UTF-8
    /// with a single NUL at its end. ``DeviceTreeNode/name`` also accepts such values.
    ///
    /// Setting a name changes the property where it is, or inserts it as the first one. Setting
    /// `nil` removes it.
    public var name: String? {
        get { self["name"]?.string }
        set {
            guard let newValue else {
                self["name"] = nil
                return
            }
            let property = EditableDeviceTree.Property(name: "name", string: newValue)
            if let index = properties.firstIndex(where: { isSameName($0.name, "name") }) {
                properties[index] = property
            } else {
                properties.insert(property, at: 0)
            }
        }
    }

    /// The number by which other nodes refer to this one, from its `AAPL,phandle` property.
    public var handle: UInt32? {
        self["AAPL,phandle"]?.integer(as: UInt32.self)
    }

    /// The first property with the given name.
    ///
    /// Setting a property replaces it where it is, or appends it. Setting `nil` removes it.
    public subscript(name: String) -> EditableDeviceTree.Property? {
        get { properties.first { isSameName($0.name, name) } }
        set {
            let index = properties.firstIndex { isSameName($0.name, name) }
            switch (index, newValue) {
            case (let index?, let newValue?): properties[index] = newValue
            case (let index?, nil): properties.remove(at: index)
            case (nil, let newValue?): properties.append(newValue)
            case (nil, nil): break
            }
        }
    }

    /// The first child with the given name.
    public func child(named name: String) -> EditableDeviceTree.Node? {
        children.first { $0.name.map { isSameName($0, name) } == true }
    }

    /// Finds a node below this one by a relative path, such as `cpus/cpu0`.
    ///
    /// A single `/` at the end is allowed. The result is `nil` for an empty path or part.
    public func descendant(at path: String) -> EditableDeviceTree.Node? {
        guard let names = pathComponents(path) else { return nil }
        var node = self
        for name in names {
            guard let child = node.child(named: name) else { return nil }
            node = child
        }
        return node
    }

    /// The first node that meets a condition: this one, or else one below it.
    public func first(where condition: (EditableDeviceTree.Node) throws -> Bool) rethrows -> EditableDeviceTree.Node? {
        if try condition(self) { return self }
        for child in children {
            if let match = try child.first(where: condition) { return match }
        }
        return nil
    }
}
