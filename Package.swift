// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TokenGrafos",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "TokenGraph", targets: ["TokenGraph"]),
    ],
    targets: [
        .target(
            name: "TokenGrafosCore"
        ),
        .executableTarget(
            name: "TokenGraph",
            dependencies: ["TokenGrafosCore"],
            path: "Sources/TokenGrafos",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "TokenGrafosTests",
            dependencies: ["TokenGrafosCore"]
        ),
    ]
)
