// swift-tools-version:5.9
import PackageDescription

// Pure Swift logic without any device dependency, so it can be unit tested
// with `swift test` on a plain macOS runner.
let package = Package(
    name: "LocSpoofCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(name: "LocSpoofCore", targets: ["LocSpoofCore"]),
    ],
    targets: [
        .target(name: "LocSpoofCore"),
        .testTarget(name: "LocSpoofCoreTests", dependencies: ["LocSpoofCore"]),
    ]
)
