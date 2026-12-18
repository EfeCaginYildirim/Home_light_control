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
        .executableTarget(
            name: "WiZKontrol",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: ".",
            exclude: ["Info.plist", "Package.swift"]
        )
    ]
)
