// swift-tools-version: 6.4
import PackageDescription

extension Target.Dependency {
    static var tca: Self {
        .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
    }
    static var dependencies: Self {
        .product(name: "Dependencies", package: "swift-dependencies")
    }
    static var dependenciesMacros: Self {
        .product(name: "DependenciesMacros", package: "swift-dependencies")
    }
    static var snapshotTesting: Self {
        .product(name: "SnapshotTesting", package: "swift-snapshot-testing")
    }
}

let package = Package(
    name: "OpenPortsPackage",
    platforms: [
        .macOS(.v27),
    ],
    products: [],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", .upToNextMajor(from: "1.0.0")),
        .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.0.0"),
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.19.0"),
    ],
    targets: [
        .target(name: "Models"),
        .target(name: "NetworkService", dependencies: ["Models", .dependencies, .dependenciesMacros]),
        .target(name: "PortsServiceFeature", dependencies: [.tca, "Models", "NetworkService"]),
        .target(
            name: "AppFeature",
            dependencies: [.tca, "Models", "PortsServiceFeature"]
        ),
        .testTarget(
            name: "AppFeatureTests",
            dependencies: [
                "AppFeature",
                "Models",
                "NetworkService",
                "PortsServiceFeature",
                .tca,
                .dependencies,
                .dependenciesMacros,
                .snapshotTesting,
            ],
            exclude: ["__Snapshots__"]
        ),
    ]
)

let featureTargets = package.targets
    .filter { $0.name.hasSuffix("Feature") }
    .map(\.name)
package.products.append(contentsOf: featureTargets.map { .library(name: $0, targets: [$0]) })
