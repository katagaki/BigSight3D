// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BigSightPack",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "BigSightPack", targets: ["BigSightPack"])],
    targets: [
        .target(name: "BigSightPack"),
        .executableTarget(name: "bspack-check", dependencies: ["BigSightPack"])
    ]
)
