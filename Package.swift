// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CartwiseCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CartwiseCore", path: "Cartwise/Core"),
        .testTarget(name: "CartwiseCoreTests", dependencies: ["CartwiseCore"]),
    ]
)
