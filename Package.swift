// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "FluxWall",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "FluxWall", targets: ["FluxWallApp"])
    ],
    targets: [
        .target(
            name: "FluxWallCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("IOKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "FluxWallApp",
            dependencies: ["FluxWallCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation")
            ]
        ),
        .testTarget(
            name: "FluxWallTests",
            dependencies: ["FluxWallCore", "FluxWallApp"]
        )
    ]
)
