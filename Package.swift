// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HerdrPulse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "HerdrPulse"),
        .testTarget(name: "HerdrPulseTests", dependencies: ["HerdrPulse"])
    ]
)
