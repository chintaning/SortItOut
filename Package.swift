// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SortItOut",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SortItOut", targets: ["SortItOut"])
    ],
    targets: [
        .executableTarget(
            name: "SortItOut",
            path: "Sources/SortItOut"
        ),
        .testTarget(
            name: "SortItOutTests",
            dependencies: ["SortItOut"],
            path: "Tests/SortItOutTests"
        )
    ]
)
