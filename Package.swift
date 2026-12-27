// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProbeBar",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ProbeBarCore", targets: ["ProbeBarCore"]),
        .executable(name: "ProbeBar", targets: ["ProbeBarApp"]),
    ],
    targets: [
        .target(
            name: "ProbeBarCore",
            path: "Sources/ProbeBarCore"
        ),
        .executableTarget(
            name: "ProbeBarApp",
            dependencies: ["ProbeBarCore"],
            path: "Sources/ProbeBarApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "ProbeBarCoreTests",
            dependencies: ["ProbeBarCore"],
            path: "Tests/ProbeBarCoreTests"
        ),
    ]
)
