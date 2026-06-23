// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VTFEditMac",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "VTFEditMac", targets: ["VTFEditMac"]),
        .library(name: "VTFKit", targets: ["VTFKit"]),
    ],
    targets: [
        .target(name: "VTFKit"),
        .executableTarget(
            name: "VTFEditMac",
            dependencies: ["VTFKit"]
        ),
        .testTarget(
            name: "VTFKitTests",
            dependencies: ["VTFKit"]
        ),
    ]
)
