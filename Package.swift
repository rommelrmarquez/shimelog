// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ShimeLog",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ShimeLog", targets: ["ShimeLog"]),
    ],
    targets: [
        .target(name: "ShimeLogCore"),
        .executableTarget(
            name: "ShimeLog",
            dependencies: ["ShimeLogCore"]
        ),
        .testTarget(
            name: "ShimeLogCoreTests",
            dependencies: ["ShimeLogCore"]
        ),
    ]
)
