# DeviceTreeKit

A Swift library that reads, builds, changes and writes Apple's device trees: the binary format that
the boot loader of Apple's devices hands to the kernel. This is an independent implementation, not
made or endorsed by Apple.

Its types for reading have the names and the behaviour of macOS's private framework DeviceTreeKit.
It neither contains nor loads that framework.

## Use

```swift
.package(url: "https://github.com/pitayaOS/DeviceTreeKit.git", from: "0.1.0")
```

It needs Swift 6.4 and macOS 12 or later, and has no dependencies. It is tested on macOS only.

### Read

```swift
import DeviceTreeKit

let tree = try DeviceTree(parsing: bytes)      // or DeviceTree(data:), which returns nil on failure
let cpu = tree.node(at: "/cpus/cpu0")
let compatible = cpu?.property(named: "compatible")?.strings
let handle = cpu?.property(named: "AAPL,phandle")?.integer(as: UInt32.self)

tree.root()?.iterateChildrenRecursively { path in
    print(path)                                // path[0] is the visited node
    return false                               // true stops
}
```

Nodes, properties and paths keep the tree's memory, except those made with
`DeviceTreeNode(nodeData:)`. A pointer does not: a property's `name` and `data`, the result of
`properties()["name"]`, a node's `id` and everything called `wrapped` are valid only as long as
something from the tree exists. `bytes`, `string` and `integer(as:)` return copies.

### Change

```swift
var tree = try EditableDeviceTree(parsing: bytes)
tree.root["model"] = .init(name: "model", string: "Example1,1")
tree.root.children.append(.init(name: "new", properties: [.init(name: "reg", integer: 1 as UInt64)]))
let changed = try tree.serialized()
```

`EditableDeviceTree` is a value. It keeps the order of properties, equal names, and the flag of
values that the boot loader is to replace. What `init(parsing:)` accepts, `serialized()` writes back
unchanged. It refuses stray bytes in places without meaning, which `DeviceTree(parsing:)` passes
over; `init(parsing:tolerating:)` passes over them too, and reports them.

Input is not trusted: all counts, lengths and the depth are checked, and errors name the offset.

### The running machine

`DeviceTree.fromRegistry()` reads the running machine's tree from the I/O Registry, or returns `nil`
on systems without IOKit. The registry does not keep the order of properties, and drivers may have
added, changed or removed some; see the function's documentation. The tree contains serial numbers.

### C structures

`import DeviceTreeKit` also provides `device_tree`, `device_tree_node` and the two iterator
structures, the `wrapped` members, `DeviceTreeNode(nodeData:)`, and the functions whose names start
with `__swift_device_tree_`, callable from Swift. Names, parameters and results are those of Apple's
framework; the code is this library's. They work on memory that the caller keeps valid. The sizes in
the structures are what everything is checked against.

## Differences from Apple's framework

Compared with macOS 27.2.1:

- `DeviceTree(data:)` copies and checks the data, and `__swift_device_tree_init` checks it. Apple's
  do neither, so there a damaged tree can crash the process later; here it is refused.
- `DeviceTree.global` and `DeviceTree()` always return `nil`. Apple's do so in an ordinary process;
  others were not tried.
- Names that are not ASCII are decoded as UTF-8. Apple's replaces their characters.
- In descriptions, control characters in names are shown as dots.
- The pointer in `DeviceTreeNodePath.wrapped` can only be used with this library's own functions,
  not with Apple's.
- `iterateChildrenRecursivelyCallback` is missing. It is a part of Apple's implementation.
- `EditableDeviceTree`, `init(parsing:)`, `fromRegistry()`, lookup by path and handle,
  `property(named:)`, and the members that return bytes, strings and integers are additions.

Both can be in one process, for instance when a system framework loads Apple's. Tested with this
library linked statically: the Swift types stay separate, casts and coding work, and the Swift
runtime gives no warning. The C structures count as the same types as Apple's, and have the same
layout. The Swift types have the same names, so looking one up by its name, as `_typeByName` does,
can return Apple's.

## Test

```sh
swift test
swift test --sanitize address    # also finds reads outside of a tree's memory
```

To test with your own device trees as well, list the files in `DEVICETREEKIT_TEST_FILES`, separated
by `:`. Messages never show their contents.

## License

[Apache-2.0](LICENSE). [CREDITS.md](CREDITS.md) lists the sources.
