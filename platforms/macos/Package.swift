// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Mochira",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Feedback"),
        .executableTarget(name: "Mochira", dependencies: ["Feedback"]),
        .testTarget(name: "MochiraTests", dependencies: ["Mochira"], path: "Tests")
    ]
)
