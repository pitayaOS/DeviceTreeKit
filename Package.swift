// swift-tools-version: 6.4
// Copyright 2026 Alex Garcia
// SPDX-License-Identifier: Apache-2.0

import PackageDescription

let settings: [SwiftSetting] = [
    .enableUpcomingFeature("ApproachableConcurrency"),
]

let package = Package(
    name: "DeviceTreeKit",
    products: [
        .library(name: "DeviceTreeKit", type: .static, targets: ["DeviceTreeKit"]),
    ],
    targets: [
        .target(name: "CDeviceTreeKit"),
        .target(
            name: "DeviceTreeKit",
            dependencies: ["CDeviceTreeKit"],
            swiftSettings: settings,
        ),
        .testTarget(
            name: "DeviceTreeKitTests",
            dependencies: ["DeviceTreeKit"],
            swiftSettings: settings,
        ),
    ]
)
