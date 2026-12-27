// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

#ifndef CDEVICETREEKIT_H
#define CDEVICETREEKIT_H

#include <stddef.h>

/// The memory that holds a device tree. It belongs to someone else.
struct device_tree {
    const void *base;
    size_t size;
};

/// A node: its address, and the number of bytes that it has with everything below it.
struct device_tree_node {
    const void *base;
    size_t size;
};

/// A position between the nodes directly below a node.
struct device_tree_node_children_iterator {
    struct device_tree_node node;
    /// The number of children before the position.
    size_t index;
    /// The distance in bytes from the node to the next child.
    size_t offset;
};

/// A position between the properties of a node.
struct device_tree_node_property_iterator {
    struct device_tree_node node;
    /// The number of properties before the position.
    size_t index;
    /// The distance in bytes from the node to the next property.
    size_t offset;
};

#endif
