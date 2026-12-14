// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AtomicCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "AtomicCore", targets: ["AtomicCore"]),
    ],
    dependencies: [
        .package(path: "../AtomicGraph/bindings/swift"),
        .package(path: "../../Frameworks Swift/CoreGraphics"),
    ],
    targets: [
        .target(
            name: "AtomicCore",
            dependencies: [
                .product(name: "AtomicGraph", package: "swift"),
                .product(name: "WinCoreGraphics", package: "CoreGraphics"),
            ]
        ),
        // Keeps the tests on the engine's deterministic layout model (`SAG_BACKGROUND_LAYOUTS=0`) unless the variable is set.
        .target(
            name: "CoreDeterministicLayoutsForTesting",
            path: "Tests/DeterministicLayoutsForTesting"
        ),
        .testTarget(
            name: "AtomicCoreTests",
            dependencies: ["AtomicCore", "CoreDeterministicLayoutsForTesting"]
        ),
        .testTarget(
            name: "SwiftUIPairTests",
            dependencies: ["AtomicCore"]
        ),
        .executableTarget(
            name: "EnvironmentStateWarmingProbe",
            dependencies: ["AtomicCore"],
            path: "Tests/EnvironmentStateWarmingProbe"
        ),
    ]
)
