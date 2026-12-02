// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MacAccent",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MacAccentCore",
            targets: ["MacAccentCore"]
        ),
        .executable(
            name: "MacAccent",
            targets: ["MacAccent"]
        )
    ],
    targets: [
        .target(
            name: "MacAccentCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "MacAccent",
            dependencies: ["MacAccentCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "MacAccentCoreTests",
            dependencies: ["MacAccentCore"]
        )
    ]
)
