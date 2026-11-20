// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PasteJar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PasteJar", path: "Sources/PasteJar")
    ]
)
