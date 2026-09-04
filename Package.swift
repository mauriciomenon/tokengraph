// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TokenGrafos",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "TokenGrafos", targets: ["TokenGrafos"]),
    ],
    targets: [
        .target(
            name: "TokenGrafosCore"
        ),
        .executableTarget(
            name: "TokenGrafos",
            dependencies: ["TokenGrafosCore"],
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
