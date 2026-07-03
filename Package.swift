// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MouseReplay",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MouseReplay", targets: ["MouseReplay"])
    ],
    targets: [
        .executableTarget(
            name: "MouseReplay",
            path: "Sources/MouseReplay"
        )
    ]
)
