// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Wire",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Wire", targets: ["Wire"])],
    dependencies: [],
    targets: [
        .target(name: "Wire", dependencies: []),
        .testTarget(name: "WireTests", dependencies: ["Wire"]),
    ]
)
