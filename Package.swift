// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WiZKontrol",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "WiZKontrol", targets: ["WiZKontrol"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.4")
    ],
    targets: [
        // UI-free core: model, networking (WiZ UDP, Home Assistant REST),
        // persistence, localization and the LightStore view model.
        .target(
            name: "WiZKontrolCore",
            path: "Sources/WiZKontrolCore"
        ),
        // Menu bar app: AppKit/SwiftUI views, app delegate and Sparkle.
        .executableTarget(
            name: "WiZKontrol",
            dependencies: [
                "WiZKontrolCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/WiZKontrol"
        ),
        .testTarget(
            name: "WiZKontrolCoreTests",
            dependencies: ["WiZKontrolCore"],
            path: "Tests/WiZKontrolCoreTests"
        )
    ]
)
