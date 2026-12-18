// swift-tools-version: 6.2
import PackageDescription

// `Store` is pure (models, sealing, the collection table, the key item); `StoreFirebase` is the only code that
// talks to Firebase, so a package that needs only the models never compiles the Firebase SDK.
let package = Package(
    name: "Store",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Store", targets: ["Store"]),
        .library(name: "StoreFirebase", targets: ["StoreFirebase"]),
    ],
    dependencies: [
        // The frozen app's pin; never lower, since an in-place upgrade inherits its disk cache.
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "12.19.3"),
    ],
    targets: [
        .target(name: "Store", dependencies: []),
        .target(
            name: "StoreFirebase",
            dependencies: [
                "Store",
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
            ]),
        .testTarget(name: "StoreTests", dependencies: ["Store"]),
        .testTarget(name: "StoreFirebaseTests", dependencies: ["StoreFirebase", "Store"]),
    ]
)
