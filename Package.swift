// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TokenGraph",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "TokenGraph", targets: ["TokenGraph"]),
    ],
    targets: [
        .target(
            name: "TokenGraphCore"
        ),
        .executableTarget(
            name: "TokenGraph",
            dependencies: ["TokenGraphCore"],
            path: "Sources/TokenGraph",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "TokenGraphTests",
            dependencies: ["TokenGraphCore"]
        ),
    ]
)
