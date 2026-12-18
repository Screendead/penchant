// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Actions",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "Actions", targets: ["Actions"])],
    dependencies: [.package(path: "../Store")],
    targets: [
        .target(name: "Actions", dependencies: ["Store"]),
        .testTarget(name: "ActionsTests", dependencies: ["Actions"]),
    ]
)
