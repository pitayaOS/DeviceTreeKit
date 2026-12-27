# Credits

DeviceTreeKit contains no code of others. This is where the facts it is built on come from.

## Binary format

- XNU, `pexpert/pexpert/device_tree.h` and `pexpert/gen/device_tree.c` (Apple, APSL 2.0): the
  layout of nodes and properties, padding, `name` and `AAPL,phandle`.
- The flag in the top bit of a property's length: public descriptions of
  [devicetree-parse](https://github.com/bazad/devicetree-parse) (Brandon Azad), confirmed with the
  device tree in a macOS restore image. The code of devicetree-parse was not used.

## Interface

- The names and types are those that macOS's private framework DeviceTreeKit (Apple) exports, as
  `dyld_info -exports` and `swift demangle` list them.
- The fields of its C structures are those that Swift's `Mirror` shows of its values.
- The behaviour behind them was observed by calling the framework with small trees made for that
  purpose. It was not disassembled, decompiled or debugged.

## Running machine

- Apple's public IOKit framework.
