// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DerushCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DerushCore", targets: ["DerushCore"])
    ],
    targets: [
        .target(name: "DerushCore"),
        .testTarget(name: "DerushCoreTests", dependencies: ["DerushCore"]),
    ]
)
