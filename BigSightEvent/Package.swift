// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BigSightEvent",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "BigSightEvent", targets: ["BigSightEvent"])],
    targets: [
        // The simulation is too slow without optimisation, even while debugging the apps.
        .target(name: "BigSightEvent", resources: [.process("Resources")],
                swiftSettings: [.unsafeFlags(["-O"])]),
        .testTarget(name: "BigSightEventTests", dependencies: ["BigSightEvent"])
    ]
)
