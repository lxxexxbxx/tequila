// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "tequila",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "tequila", targets: ["tequila"]),
        .library(name: "TequilaKit", targets: ["TequilaKit"]),
        // GUI. 실행 파일 이름이 tequila와 대소문자만 다르면 같은 파일이 되므로 TequilaApp으로 둔다
        .executable(name: "TequilaApp", targets: ["TequilaApp"]),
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
        .executableTarget(
            name: "TequilaApp",
            dependencies: ["TequilaKit"]
        ),
        .testTarget(
            name: "TequilaKitTests",
            dependencies: ["TequilaKit"]
        ),
    ]
)
