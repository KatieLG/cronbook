// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Cronbook",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Cronbook", path: "Sources/Cronbook")
    ]
)
