// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FilamentLab",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FilamentLab", targets: ["FilamentLab"])],
    targets: [
        .target(name: "FilamentLabCore"),
        .target(name: "FilamentLabStorage", dependencies: ["FilamentLabCore"]),
        .executableTarget(
            name: "FilamentLab",
            dependencies: ["FilamentLabCore", "FilamentLabStorage"],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "FilamentLabTests", dependencies: ["FilamentLabCore", "FilamentLabStorage"])
    ]
)
