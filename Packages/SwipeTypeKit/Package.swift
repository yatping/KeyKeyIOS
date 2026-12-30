// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SwipeTypeKit",
    platforms: [.iOS(.v13), .macOS(.v11), .tvOS(.v13), .visionOS(.v1)],
    products: [
        // Pure-Swift gesture decoder. No UIKit, no resources, no dependencies.
        .library(name: "SwipeTypeKit", targets: ["SwipeTypeKit"]),
        // Optional UIKit helpers (fading finger trail).
        .library(name: "SwipeTypeUI", targets: ["SwipeTypeUI"]),
    ],
    targets: [
        .target(name: "SwipeTypeKit"),
        .target(name: "SwipeTypeUI", dependencies: ["SwipeTypeKit"]),
        .testTarget(
            name: "SwipeTypeKitTests",
            dependencies: ["SwipeTypeKit"],
            resources: [.copy("Resources/en-sample.tsv")]
        ),
    ]
)
