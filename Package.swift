// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Maestra",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MaestraMotion", targets: ["MaestraMotion"]),
        .library(name: "MaestraRubric", targets: ["MaestraRubric"]),
        .library(name: "MaestraStore", targets: ["MaestraStore"]),
    ],
    targets: [
        // The tracking engine. Shared, unchanged, with the future iPhone app.
        .target(name: "MaestraMotion"),
        // Saved sessions on the device.
        .target(name: "MaestraStore", dependencies: ["MaestraMotion", "MaestraRubric"]),
        // Scoring categories, score descriptions, exercises and the sums behind a result.
        .target(name: "MaestraRubric"),
        // Mac command-line prototype around the engine.
        .executableTarget(name: "maestra-track", dependencies: ["MaestraMotion"]),
        // SIMULATED conductor with known hand positions. Test use only.
        .target(name: "SyntheticConductor"),
        .executableTarget(name: "maestra-synth", dependencies: ["SyntheticConductor"]),
        .testTarget(name: "MaestraMotionTests", dependencies: ["MaestraMotion", "SyntheticConductor"]),
        .testTarget(name: "MaestraStoreTests", dependencies: ["MaestraStore", "MaestraMotion", "MaestraRubric"]),
        .testTarget(name: "MaestraRubricTests", dependencies: ["MaestraRubric"]),
    ]
)
