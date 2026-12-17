// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AtomicCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AtomicCore", targets: ["AtomicCore"]),
    ],
    dependencies: [
        .package(path: "../AtomicGraph/bindings/swift"),
        .package(path: "../AtomicGraphics"),
        .package(path: "../AtomicRender"),
    ],
    targets: [
        .target(
            name: "AtomicCore",
            dependencies: [
                .product(name: "AtomicGraph", package: "swift"),
                .product(name: "AtomicGraphics", package: "AtomicGraphics"),
                .product(name: "AtomicRender", package: "AtomicRender"),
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
