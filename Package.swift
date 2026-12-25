// swift-tools-version: 6.0
import CompilerPluginSupport
import PackageDescription

#if os(macOS)
let platformTestTargets: [Target] = [
    .testTarget(name: "SwiftUIPairTests", dependencies: ["AtomicCore"]),
]
#else
let platformTestTargets: [Target] = []
#endif

// The systems of Apple have Combine. For Windows there is a small one here, with the same names.
#if os(Windows)
let platformTargets: [Target] = [.target(name: "Combine")]
let platformDependencies: [Target.Dependency] = ["Combine"]
#else
let platformTargets: [Target] = []
let platformDependencies: [Target.Dependency] = []
#endif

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
        .macro(name: "AtomicMacros"),
        .target(
            name: "AtomicCore",
            dependencies: [
                "AtomicMacros",
                .product(name: "AtomicGraph", package: "swift"),
                .product(name: "AtomicGraphics", package: "AtomicGraphics"),
                .product(name: "AtomicGraphicsCompatibility", package: "AtomicGraphics"),
                .product(name: "AtomicRender", package: "AtomicRender"),
            ] + platformDependencies,
            // Members of modules this one does not import, such as the attribute scopes of the system's SwiftUI that
            // AppKit brings along, stay out of sight.
            swiftSettings: [.enableUpcomingFeature("MemberImportVisibility")]
        ),
        // Keeps the tests on the engine's deterministic layout model (`SAG_BACKGROUND_LAYOUTS=0`) unless the variable is set.
        .target(
            name: "CoreDeterministicLayoutsForTesting",
            path: "Tests/DeterministicLayoutsForTesting"
        ),
        .testTarget(
            name: "AtomicCoreTests",
            dependencies: ["AtomicCore", "CoreDeterministicLayoutsForTesting"],
            swiftSettings: [.enableUpcomingFeature("MemberImportVisibility")]
        ),
        .executableTarget(
            name: "EnvironmentStateWarmingProbe",
            dependencies: ["AtomicCore"],
            path: "Tests/EnvironmentStateWarmingProbe"
        ),
    ] + platformTargets + platformTestTargets
)
