// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CoachPhone",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "CoachPhone", targets: ["CoachPhone"])],
    dependencies: [.package(path: "../Store")],
    targets: [
        .target(name: "CoachPhone", dependencies: [.product(name: "Actions", package: "Store")]),
        .testTarget(name: "CoachPhoneTests", dependencies: ["CoachPhone"]),
    ]
)
