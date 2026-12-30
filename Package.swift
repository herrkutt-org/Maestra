// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Maestra",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MaestraCapture", targets: ["MaestraCapture"]),
        .library(name: "MaestraMotion", targets: ["MaestraMotion"]),
        .library(name: "MaestraRubric", targets: ["MaestraRubric"]),
        .library(name: "MaestraSound", targets: ["MaestraSound"]),
        .library(name: "MaestraStore", targets: ["MaestraStore"]),
    ],
    targets: [
        // The tracking engine. Shared, unchanged, with the future iPhone app.
        .target(name: "MaestraMotion"),
        // Checks the camera setup and writes the recording.
        .target(name: "MaestraCapture"),
        // Saved sessions on the device.
        .target(name: "MaestraStore", dependencies: ["MaestraMotion", "MaestraRubric", "MaestraSound"]),
        // Listens to a video's sound on the device and compares it with the gesture.
        .target(name: "MaestraSound"),
        // Scoring categories, score descriptions, exercises and the sums behind a result.
        .target(name: "MaestraRubric"),
        // Mac command-line prototype around the engine.
        .executableTarget(name: "maestra-track", dependencies: ["MaestraMotion", "MaestraSound", "MaestraStore"]),
        // Reads a diagnostic file made by the app.
        .executableTarget(name: "maestra-diagnose", dependencies: ["MaestraStore", "MaestraMotion", "MaestraSound"]),
        // SIMULATED conductor with known hand positions. Test use only.
        .target(name: "SyntheticConductor"),
        .executableTarget(name: "maestra-synth", dependencies: ["SyntheticConductor"]),
        .testTarget(name: "MaestraMotionTests", dependencies: ["MaestraMotion", "SyntheticConductor"]),
        .testTarget(name: "MaestraCaptureTests", dependencies: ["MaestraCapture", "SyntheticConductor"]),
        .testTarget(name: "MaestraStoreTests", dependencies: ["MaestraStore", "MaestraMotion", "MaestraRubric", "MaestraSound"]),
        .testTarget(name: "MaestraSoundTests", dependencies: ["MaestraSound"]),
        .testTarget(name: "MaestraRubricTests", dependencies: ["MaestraRubric"]),
    ]
)
