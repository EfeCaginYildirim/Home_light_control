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
            exclude: ["Info.plist", "Package.swift", "README.md", "Resources", "build-release.sh",
                      "ReleaseNotes-v1.0.0.md", "ReleaseNotes-v1.1.0.md", "ReleaseNotes-v1.2.0.md", "ReleaseNotes-v2.0.0.md", "ReleaseNotes-v2.1.0.md", "ReleaseNotes-v2.1.1.md", "ReleaseNotes-v2.1.2.md", "ReleaseNotes-v2.1.3.md", "ReleaseNotes-v2.1.4.md",
                      "release-v1.1.0", "release-v1.2.0", "release-v2.0.0", "release-v2.1.0", "release-v2.1.1", "release-v2.1.2", "release-v2.1.3", "release-v2.1.4"]
        )
    ]
)
