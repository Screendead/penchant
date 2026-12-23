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
        // The made-up people and the scoring the statistics model is judged on, and their command line. Neither is a
        // product: the app never links them.
        .target(name: "InsightsTruth", dependencies: ["Engine"]),
        .executableTarget(name: "InsightsTruthRun", dependencies: ["Engine", "InsightsTruth"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "InsightsTruth", .product(name: "Store", package: "Store")]),
    ]
)
