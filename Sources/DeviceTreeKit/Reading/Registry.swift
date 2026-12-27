// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

#if canImport(IOKit)
import CoreFoundation
import IOKit
#endif

extension DeviceTree {
    /// Always `nil`, as in Apple's framework for an ordinary process. Use ``fromRegistry()``.
    public static var global: DeviceTree? { nil }

    /// Always returns `nil`, as Apple's framework does for an ordinary process. Use
    /// ``fromRegistry()``.
    public init?() {
        return nil
    }

    /// Reads the current tree of the running machine, or returns `nil` if it is not available.
    ///
    /// It comes from the `IODeviceTree` plane of the I/O Registry, which differs from what the boot
    /// loader has handed to the kernel:
    ///
    /// - The order of properties is lost. They are sorted by name.
    /// - Drivers may have added, changed or removed properties and nodes. Only properties whose value
    ///   is raw data and whose name fits the format are included.
    /// - No property is marked as a placeholder.
    ///
    /// The tree contains serial numbers and other identifiers of the machine.
    public static func fromRegistry() -> DeviceTree? {
        #if canImport(IOKit)
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "\(kIODeviceTreePlane):/")
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        guard let root = EditableDeviceTree.Node(registryEntry: entry, depth: 0),
            let tree = try? DeviceTree(EditableDeviceTree(root: root))
        else { return nil }
        return tree
        #else
        return nil
        #endif
    }
}

#if canImport(IOKit)
extension EditableDeviceTree.Node {
    /// Copies a registry entry with everything below it, or returns `nil` if that fails.
    fileprivate init?(registryEntry entry: io_registry_entry_t, depth: Int) {
        guard depth <= DeviceTree.maximumDepth else { return nil }

        var dictionary: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &dictionary, kCFAllocatorDefault, 0)
            == KERN_SUCCESS,
            let values = dictionary?.takeRetainedValue() as? [String: Any]
        else { return nil }
        self.init()
        for (name, value) in values.sorted(by: { $0.key < $1.key }) {
            guard CFGetTypeID(value as CFTypeRef) == CFDataGetTypeID(),
                name.utf8.count <= DeviceTree.maximumPropertyNameLength,
                !name.utf8.contains(0)
            else { continue }
            let data = value as! CFData
            let bytes = withExtendedLifetime(data) {
                Array(UnsafeBufferPointer(start: CFDataGetBytePtr(data), count: CFDataGetLength(data)))
            }
            properties.append(.init(name: name, bytes: bytes))
        }

        guard let entries = registryChildren(of: entry) else { return nil }
        defer { entries.forEach { IOObjectRelease($0) } }
        for entry in entries {
            guard let node = EditableDeviceTree.Node(registryEntry: entry, depth: depth + 1) else {
                return nil
            }
            children.append(node)
        }
    }
}

/// The entries below one, which the caller has to release, or `nil` if that fails.
private func registryChildren(of entry: io_registry_entry_t) -> [io_registry_entry_t]? {
    // An iterator ends early when the registry changes meanwhile, and only then is invalid.
    for _ in 0..<10 {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(entry, kIODeviceTreePlane, &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }

        var children: [io_registry_entry_t] = []
        while case let child = IOIteratorNext(iterator), child != 0 {
            children.append(child)
        }
        if IOIteratorIsValid(iterator) != 0 { return children }
        children.forEach { IOObjectRelease($0) }
    }
    return nil
}
#endif
