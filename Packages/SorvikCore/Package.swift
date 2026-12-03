// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SorvikCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SorvikCore", targets: ["SorvikCore"]),
    ],
    targets: [
        .target(
            name: "SorvikCore",
            resources: [.copy("Resources/SampleRules")]
        ),
        .testTarget(
            name: "SorvikCoreTests",
            dependencies: ["SorvikCore"]
        ),
    ]
)
