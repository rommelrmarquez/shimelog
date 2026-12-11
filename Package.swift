// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nippo",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Nippo", targets: ["Nippo"]),
    ],
    targets: [
        .target(name: "NippoCore"),
        .executableTarget(
            name: "Nippo",
            dependencies: ["NippoCore"]
        ),
        .testTarget(
            name: "NippoCoreTests",
            dependencies: ["NippoCore"]
        ),
    ]
)
