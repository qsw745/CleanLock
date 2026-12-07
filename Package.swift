// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CleanLock",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "CleanLockCore",
            targets: ["CleanLockCore"]
        ),
        .executable(
            name: "CleanLock",
            targets: ["CleanLock"]
        )
    ],
    targets: [
        .target(
            name: "CleanLockCore",
            path: "Sources/CleanLockCore"
        ),
        .executableTarget(
            name: "CleanLock",
            dependencies: ["CleanLockCore"],
            path: "Sources/CleanLock",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "CleanLockTests",
            dependencies: ["CleanLockCore"],
            path: "Tests/CleanLockTests"
        )
    ]
)
