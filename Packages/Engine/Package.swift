// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Engine", targets: ["Engine"])],
    dependencies: [],
    targets: [
        .target(name: "Engine", dependencies: []),
        .testTarget(name: "EngineTests", dependencies: ["Engine"]),
    ]
)
