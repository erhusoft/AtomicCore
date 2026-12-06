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
        // Keeps the tests on the engine's deterministic layout model (`SAG_BACKGROUND_LAYOUTS=0`) unless the variable is set.
        .target(
            name: "CoreDeterministicLayoutsForTesting",
            path: "Tests/DeterministicLayoutsForTesting"
        ),
        .testTarget(
            name: "SAGCoreTests",
            dependencies: ["SAGCore", "CoreDeterministicLayoutsForTesting"]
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
