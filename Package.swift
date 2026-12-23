// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lunar",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "Lunar", targets: ["LunarApp"]),
        .library(name: "Shared", targets: ["Shared"]),
        .library(name: "BrowserCore", targets: ["BrowserCore"]),
        .library(name: "BrowserEngineAdapter", targets: ["BrowserEngineAdapter"]),
        .library(name: "PrivacyEngine", targets: ["PrivacyEngine"]),
        .library(name: "NetworkEngine", targets: ["NetworkEngine"]),
        .library(name: "MetalEngine", targets: ["MetalEngine"]),
        .library(name: "VideoEngine", targets: ["VideoEngine"]),
        .library(name: "AIEngine", targets: ["AIEngine"]),
        .library(name: "UI", targets: ["UI"])
    ],
    targets: [
        .target(
            name: "Shared",
            path: "Sources/Shared"
        ),
        .target(
            name: "PrivacyEngine",
            dependencies: ["Shared"],
            path: "Sources/PrivacyEngine"
        ),
        .target(
            name: "NetworkEngine",
            dependencies: ["Shared"],
            path: "Sources/NetworkEngine"
        ),
        .target(
            name: "BrowserEngineAdapter",
            dependencies: ["Shared"],
            path: "Sources/BrowserEngineAdapter",
            linkerSettings: [
                .linkedFramework("WebKit")
            ]
        ),
        .target(
            name: "MetalEngine",
            dependencies: ["Shared"],
            path: "Sources/MetalEngine",
            resources: [
                .copy("Shaders.metal")
            ],
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("MetalFX"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .target(
            name: "BrowserCore",
            dependencies: ["Shared", "BrowserEngineAdapter", "PrivacyEngine", "NetworkEngine"],
            path: "Sources/BrowserCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("WebKit")
            ]
        ),
        .target(
            name: "VideoEngine",
            dependencies: ["Shared", "MetalEngine"],
            path: "Sources/VideoEngine",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("WebKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit")
            ]
        ),
        .target(
            name: "AIEngine",
            dependencies: ["Shared", "BrowserCore"],
            path: "Sources/AIEngine"
        ),
        .target(
            name: "UI",
            dependencies: ["Shared", "BrowserCore"],
            path: "Sources/UI",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit")
            ]
        ),
        .executableTarget(
            name: "LunarApp",
            dependencies: ["Shared", "BrowserCore", "UI"],
            path: "Sources/LunarApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "BrowserCoreTests",
            dependencies: ["BrowserCore", "BrowserEngineAdapter", "PrivacyEngine", "NetworkEngine", "Shared", "VideoEngine"],
            path: "Tests/BrowserCoreTests"
        ),
        .testTarget(
            name: "MetalEngineTests",
            dependencies: ["MetalEngine", "Shared"],
            path: "Tests/MetalEngineTests"
        ),
        .testTarget(
            name: "AIEngineTests",
            dependencies: ["AIEngine", "BrowserCore", "Shared"],
            path: "Tests/AIEngineTests"
        )
    ]
)
