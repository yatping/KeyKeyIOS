// swift-tools-version: 5.9
import PackageDescription

/// KeyKeyEngineFFI.xcframework is produced by `Scripts/build-engine.sh` (or `make engine`)
/// from the pinned Vendor/KeyKeyMac submodule. It is a build artefact and is not committed.
let package = Package(
    name: "KeyKeyCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "KeyKeyCore", targets: ["KeyKeyCore"]),
        .library(name: "KeyKeyKeyboard", targets: ["KeyKeyKeyboard"]),
    ],
    dependencies: [
        .package(path: "../SwipeTypeKit"),
    ],
    targets: [
        .binaryTarget(name: "KeyKeyEngineFFI", path: "Artifacts/KeyKeyEngineFFI.xcframework"),
        .target(
            name: "KeyKeyCore",
            dependencies: ["KeyKeyEngineFFI"],
            linkerSettings: [.linkedLibrary("sqlite3"), .linkedFramework("CoreFoundation")]
        ),
        .target(
            name: "KeyKeyKeyboard",
            dependencies: [
                "KeyKeyCore",
                .product(name: "SwipeTypeKit", package: "SwipeTypeKit"),
                .product(name: "SwipeTypeUI", package: "SwipeTypeKit"),
            ]
        ),
        .testTarget(name: "KeyKeyCoreTests", dependencies: ["KeyKeyCore"]),
        .testTarget(name: "KeyKeyKeyboardTests", dependencies: ["KeyKeyKeyboard"]),
    ]
)
