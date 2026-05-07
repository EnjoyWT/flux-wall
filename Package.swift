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
    dependencies: [
        .package(url: "https://github.com/onevcat/Kingfisher.git", from: "8.0.0")
    ],
    targets: [
        .target(
            name: "FluxWallCore",
            dependencies: ["Kingfisher"],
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
            dependencies: [
                "FluxWallCore",
                "Kingfisher"
            ],
            resources: [
                .process("Resources")
            ],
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
