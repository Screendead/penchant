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
        .testTarget(name: "EngineTests", dependencies: ["Engine", .product(name: "Store", package: "Store")]),
    ]
)
