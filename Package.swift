// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClipDictate",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "ClipDictate",
            targets: ["ClipDictate"]
        )
    ],
    dependencies: [
        // Keep dependency-free for the V1 scaffold.
    ],
    targets: [
        .executableTarget(
            name: "ClipDictate",
            path: "Sources/ClipDictate",
            resources: [
                .process("../../Resources")
            ]
        ),
        .testTarget(
            name: "ClipDictateTests",
            dependencies: ["ClipDictate"],
            path: "Tests/ClipDictateTests"
        )
    ]
)
