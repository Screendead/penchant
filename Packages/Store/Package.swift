// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Store",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Store", targets: ["Store"])],
    dependencies: [],
    targets: [
        .target(name: "Store", dependencies: []),
        .testTarget(name: "StoreTests", dependencies: ["Store"]),
    ]
)
