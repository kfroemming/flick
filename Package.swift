// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Flick",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Flick", targets: ["Flick"])
    ],
    targets: [
        .target(
            name: "FlickCore",
            path: "Sources/Flick",
            exclude: ["FlickApp.swift"]
        ),
        .executableTarget(
            name: "Flick",
            dependencies: ["FlickCore"],
            path: "Sources/Flick",
            exclude: ["Accessibility", "Gestures", "Models", "UI"],
            sources: ["FlickApp.swift"]
        ),
        .testTarget(
            name: "FlickTests",
            dependencies: ["FlickCore"],
            path: "Tests/FlickTests"
        )
    ]
)
