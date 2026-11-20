// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SAGCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SAGCore", targets: ["SAGCore"]),
    ],
    dependencies: [
        .package(path: "../SwiftAttributeGraph"),
    ],
    targets: [
        .target(
            name: "SAGCore",
            dependencies: [
                .product(name: "SwiftAttributeGraph", package: "SwiftAttributeGraph"),
            ]
        ),
        .testTarget(
            name: "SAGCoreTests",
            dependencies: ["SAGCore"]
        ),
    ]
)
