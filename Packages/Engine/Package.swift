// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Engine", targets: ["Engine"])],
    dependencies: [.package(path: "../Store"), .package(path: "../Wire")],
    targets: [
        .target(
            name: "Engine",
            dependencies: [.product(name: "Store", package: "Store"), .product(name: "Wire", package: "Wire")]),
        // The made-up people and the harness the link model is judged on; the tests' only, never in the app.
        .target(name: "EngineTruth", dependencies: ["Engine", .product(name: "Store", package: "Store")]),
        .testTarget(
            name: "EngineTests", dependencies: ["Engine", "EngineTruth", .product(name: "Store", package: "Store")]),
        // The link model's gates and null simulations: compiled by every `swift test`, run only when CALIBRATION is
        // set (the scheduled calibration job).
        .testTarget(name: "CalibrationTests", dependencies: ["Engine", "EngineTruth"]),
    ]
)
