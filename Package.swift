// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Planeo",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Planeo", path: "Sources/Planeo")]
)
