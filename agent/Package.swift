// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ezpod",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ezpod", targets: ["EzpodAgent"]),
    ],
    dependencies: [
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.0.0"),
        .package(url: "https://github.com/hummingbird-project/hummingbird-websocket.git", from: "2.0.0"),
    ],
    targets: [
        .target(name: "EzpodCore"),
        .executableTarget(
            name: "EzpodAgent",
            dependencies: [
                "EzpodCore",
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "HummingbirdWebSocket", package: "hummingbird-websocket"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "EzpodCoreTests", dependencies: ["EzpodCore"]),
    ]
)
