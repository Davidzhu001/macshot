// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "WeShot",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "WeShot", path: "Sources/WeShot")]
)
