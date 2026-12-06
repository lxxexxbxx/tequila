// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "tequila",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "tequila", targets: ["tequila"]),
        .library(name: "TequilaKit", targets: ["TequilaKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "TequilaKit"),
        .executableTarget(
            name: "tequila",
            dependencies: [
                "TequilaKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "TequilaKitTests",
            dependencies: ["TequilaKit"]
        ),
    ]
)
