// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacDynamicIsland",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "MacDynamicIsland", targets: ["MacDynamicIsland"]),
    ],
    targets: [
        .target(
            name: "MacDynamicIslandKit",
            path: "Sources/MacDynamicIslandKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "MacDynamicIsland",
            dependencies: ["MacDynamicIslandKit"],
            path: "Sources/MacDynamicIsland",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MacDynamicIslandKitTests",
            dependencies: ["MacDynamicIslandKit"],
            path: "Tests/MacDynamicIslandKitTests"
        ),
    ]
)
