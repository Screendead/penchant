// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kit",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Kit", targets: ["Kit"])],
    dependencies: [],
    targets: [
        .target(name: "Kit", dependencies: []),
        .testTarget(name: "KitTests", dependencies: ["Kit"]),
    ]
)
