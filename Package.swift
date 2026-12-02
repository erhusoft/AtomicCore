// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SAGCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SAGCore", targets: ["SAGCore"]),
    ],
    dependencies: [
        .package(path: "../AttributeGraph"),
        .package(path: "../CoreGraphics"),
    ],
    targets: [
        .target(
            name: "SAGCore",
            dependencies: [
                .product(name: "SwiftAttributeGraph", package: "AttributeGraph"),
                .product(name: "WinCoreGraphics", package: "CoreGraphics"),
            ]
        ),
        .testTarget(
            name: "SAGCoreTests",
            dependencies: ["SAGCore"]
        ),
        .testTarget(
            name: "SwiftUIPairTests",
            dependencies: ["SAGCore"]
        ),
        .executableTarget(
            name: "EnvironmentStateWarmingProbe",
            dependencies: ["SAGCore"],
            path: "Tests/EnvironmentStateWarmingProbe"
        ),
    ]
)
