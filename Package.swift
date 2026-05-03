// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "DeskMotion",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "DeskMotion", targets: ["DeskMotionApp"])
    ],
    targets: [
        .target(
            name: "DeskMotion",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .executableTarget(
            name: "DeskMotionApp",
            dependencies: ["DeskMotion"],
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "DeskMotionTests",
            dependencies: ["DeskMotion"]
        )
    ]
)
