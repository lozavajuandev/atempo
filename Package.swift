// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Atempo",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AtempoCore", targets: ["AtempoCore"]),
        .executable(name: "Atempo", targets: ["Atempo"])
    ],
    targets: [
        .target(name: "AtempoCore"),
        .executableTarget(name: "Atempo", dependencies: ["AtempoCore"]),
        .testTarget(name: "AtempoCoreTests", dependencies: ["AtempoCore"]),
        .testTarget(name: "AtempoTests", dependencies: ["Atempo", "AtempoCore"])
    ]
)
