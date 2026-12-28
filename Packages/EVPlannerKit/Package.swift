// swift-tools-version: 6.2
import PackageDescription

// Module boundaries and allowed dependencies are specified in
// docs/Architecture/01-MODULES.md and docs/Architecture/02-DEPENDENCY-RULES.md.
// Only EVAppComposition is exposed as a product: the app target may depend on
// nothing else, which enforces the composition-root rule structurally.

let package = Package(
    name: "EVPlannerKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "EVAppComposition", targets: ["EVAppComposition"]),
    ],
    targets: [
        .target(name: "EVCore"),
        .target(name: "EVDomain", dependencies: ["EVCore"]),
        .target(name: "EVApplication", dependencies: ["EVCore", "EVDomain"]),
        .target(name: "EVPersistence", dependencies: ["EVCore", "EVDomain", "EVApplication"]),
        .target(name: "EVMapKitAdapters", dependencies: ["EVCore", "EVDomain", "EVApplication"]),
        .target(name: "EVChargingAPIClient", dependencies: ["EVCore", "EVDomain", "EVApplication"]),
        .target(
            name: "EVDesignSystem",
            dependencies: ["EVCore"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "EVFeaturePlanning",
            dependencies: ["EVApplication", "EVDesignSystem"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "EVFeatureTrip",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVDesignSystem"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "EVFeatureLibrary",
            dependencies: ["EVApplication", "EVDesignSystem"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "EVFeatureSettings",
            dependencies: ["EVApplication", "EVDesignSystem"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "EVAppComposition",
            dependencies: [
                "EVCore",
                "EVDomain",
                "EVApplication",
                "EVPersistence",
                "EVMapKitAdapters",
                "EVChargingAPIClient",
                "EVDesignSystem",
                "EVFeaturePlanning",
                "EVFeatureTrip",
                "EVFeatureLibrary",
                "EVFeatureSettings",
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "EVCoreTests", dependencies: ["EVCore"]),
        .testTarget(name: "EVDomainTests", dependencies: ["EVCore", "EVDomain"]),
        .testTarget(
            name: "EVPersistenceTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVPersistence"]
        ),
        .testTarget(
            name: "EVApplicationTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication"]
        ),
        .testTarget(
            name: "EVMapKitAdaptersTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVMapKitAdapters"]
        ),
        .testTarget(
            name: "EVChargingAPIClientTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVChargingAPIClient"]
        ),
        .testTarget(name: "EVDesignSystemTests", dependencies: ["EVCore", "EVDesignSystem"]),
        .testTarget(
            name: "EVFeaturePlanningTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVDesignSystem", "EVFeaturePlanning"]
        ),
        .testTarget(
            name: "EVFeatureTripTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVDesignSystem", "EVFeatureTrip"]
        ),
        .testTarget(
            name: "EVFeatureSettingsTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVDesignSystem", "EVFeatureSettings"]
        ),
        .testTarget(
            name: "EVFeatureLibraryTests",
            dependencies: ["EVCore", "EVDomain", "EVApplication", "EVDesignSystem", "EVFeatureLibrary"]
        ),
    ]
)
