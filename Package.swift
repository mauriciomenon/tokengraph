// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TokenGraph",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TokenGraph", targets: ["TokenGraph"])
    ],
    dependencies: [
        .package(url: "https://github.com/facebook/zstd.git", exact: "1.5.7")
    ],
    targets: [
        .target(
            name: "TokenGraphCore",
            dependencies: [.product(name: "libzstd", package: "zstd")]
        ),
        .executableTarget(
            name: "TokenGraph",
            dependencies: ["TokenGraphCore"],
            path: "Sources/TokenGraph",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "TokenGraphTests",
            dependencies: ["TokenGraphCore", .product(name: "libzstd", package: "zstd")]
        )
    ]
)
