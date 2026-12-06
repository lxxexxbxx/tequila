// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "bottle",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "bottle", targets: ["bottle"]),
        .library(name: "BottleKit", targets: ["BottleKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "BottleKit"),
        .executableTarget(
            name: "bottle",
            dependencies: [
                "BottleKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "BottleKitTests",
            dependencies: ["BottleKit"]
        ),
    ]
)
