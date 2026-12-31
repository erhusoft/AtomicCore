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

let package = Package(
    name: "AtomicCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AtomicCore", targets: ["AtomicCore"]),
        // Combine on macOS; on Windows, which has none, a small one with the same names.
        .library(name: "AtomicCombine", targets: ["AtomicCombine"]),
        // What the Foundation of Windows lacks of the Foundation of the Mac, with Apple's names; on macOS it has nothing.
        .library(name: "AtomicFoundationAdditions", targets: ["AtomicFoundationAdditions"]),
        // Accessibility on macOS; on Windows, which has none, the part of it AtomicCore and AtomicUI use, with the same names.
        .library(name: "AtomicAccessibility", targets: ["AtomicAccessibility"]),
        // The symbol effects of Symbols on macOS; ours, with the same names, on Windows.
        .library(name: "AtomicSymbols", targets: ["AtomicSymbols"]),
        // DeveloperToolsSupport on macOS; on Windows, the resource types and the preview layout, with the same names.
        .library(name: "AtomicDeveloperToolsSupport", targets: ["AtomicDeveloperToolsSupport"]),
        // The Logger of OSLog on macOS; on Windows, with the same names, one that writes in the console.
        .library(name: "AtomicOSLog", targets: ["AtomicOSLog"]),
    ],
    dependencies: [
        .package(path: "../AtomicGraph/bindings/swift"),
        .package(path: "../AtomicGraphics"),
        .package(path: "../AtomicRender"),
    ],
    targets: [
        .macro(name: "AtomicMacros"),
        .target(name: "AtomicCombine"),
        .target(name: "AtomicAccessibility", dependencies: [.product(name: "AtomicGraphics", package: "AtomicGraphics")]),
        .target(name: "AtomicSymbols"),
        .target(name: "AtomicOSLog"),
        .target(
            name: "AtomicDeveloperToolsSupport",
            dependencies: [.product(name: "AtomicGraphics", package: "AtomicGraphics")]
        ),
        // On Windows it writes amounts of time with the ICU that Foundation brings, which has to be linked by name.
        .target(
            name: "AtomicFoundationAdditions",
            linkerSettings: [.linkedLibrary("_FoundationICU", .when(platforms: [.windows]))]
        ),
        .target(
            name: "AtomicCore",
            dependencies: [
                "AtomicMacros",
                "AtomicCombine",
                "AtomicFoundationAdditions",
                "AtomicAccessibility",
                "AtomicOSLog",
                .product(name: "AtomicGraph", package: "swift"),
                .product(name: "AtomicGraphics", package: "AtomicGraphics"),
                .product(name: "AtomicGraphicsCompatibility", package: "AtomicGraphics"),
                .product(name: "AtomicRender", package: "AtomicRender"),
            ],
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
            dependencies: [
                "AtomicCore", "AtomicCombine", "AtomicFoundationAdditions", "AtomicAccessibility", "AtomicOSLog",
                "CoreDeterministicLayoutsForTesting",
            ],
            swiftSettings: [.enableUpcomingFeature("MemberImportVisibility")]
        ),
        .executableTarget(
            name: "EnvironmentStateWarmingProbe",
            dependencies: ["AtomicCore"],
            path: "Tests/EnvironmentStateWarmingProbe"
        ),
    ] + platformTestTargets
)
