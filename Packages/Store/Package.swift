// swift-tools-version: 6.2
import PackageDescription

// `Store` is pure (models, sealing, the collection table, the key item); `StoreFirebase` is the only code that
// talks to Firebase, so a package that needs only the models never compiles the Firebase SDK. `Actions` lives here
// because the write API (`Writes`, `DocumentWrite`'s initialiser, `FirestoreStore.apply`) is `package`: only code in
// this package can make a write, so Actions is the store's only writer and the compiler holds everyone else to it.
// `ActionsFirebase` makes the Firestore store a `Journal`, so Actions and its tests never compile Firebase.
let package = Package(
    name: "Store",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Store", targets: ["Store"]),
        .library(name: "StoreFirebase", targets: ["StoreFirebase"]),
        .library(name: "Actions", targets: ["Actions"]),
        .library(name: "ActionsFirebase", targets: ["ActionsFirebase"]),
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
                .product(name: "FirebaseAppCheck", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
            ]),
        .target(name: "Actions", dependencies: ["Store"]),
        .target(name: "ActionsFirebase", dependencies: ["Actions", "StoreFirebase", "Store"]),
        .testTarget(name: "StoreTests", dependencies: ["Store"], exclude: ["Indexes/firestore.indexes.master.json"]),
        .testTarget(name: "StoreFirebaseTests", dependencies: ["StoreFirebase", "Store", "Actions", "ActionsFirebase"]),
        .testTarget(name: "ActionsTests", dependencies: ["Actions", "Store"]),
    ]
)
