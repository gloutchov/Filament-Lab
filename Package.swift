// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FilamentLab",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FilamentLab", targets: ["FilamentLab"])],
    targets: [
        .target(name: "FilamentLabCore"),
        .target(name: "FilamentLabImport", dependencies: ["FilamentLabCore"]),
        .target(name: "FilamentLabStorage", dependencies: ["FilamentLabCore", "FilamentLabImport"]),
        .target(name: "FilamentLabDocument", dependencies: ["FilamentLabCore"]),
        .target(name: "FilamentLabAI", dependencies: ["FilamentLabCore"]),
        .target(name: "FilamentLabPublishing", dependencies: ["FilamentLabCore"], resources: [.process("Resources")]),
        .executableTarget(
            name: "FilamentLab",
            dependencies: ["FilamentLabCore", "FilamentLabStorage", "FilamentLabImport", "FilamentLabDocument", "FilamentLabAI", "FilamentLabPublishing"],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "FilamentLabTests", dependencies: ["FilamentLabCore", "FilamentLabStorage", "FilamentLabImport", "FilamentLabDocument", "FilamentLabAI", "FilamentLabPublishing"])
    ]
)
