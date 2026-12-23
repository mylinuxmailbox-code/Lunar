// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lunar",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "Lunar", targets: ["LunarApp"]),
        .executable(name: "lunar-theme-cli", targets: ["LunarThemeCLI"]),
        .library(name: "Shared", targets: ["Shared"]),
        .library(name: "BrowserCore", targets: ["BrowserCore"]),
        .library(name: "BrowserEngineAdapter", targets: ["BrowserEngineAdapter"]),
        .library(name: "PrivacyEngine", targets: ["PrivacyEngine"]),
        .library(name: "NetworkEngine", targets: ["NetworkEngine"]),
        .library(name: "MetalEngine", targets: ["MetalEngine"]),
        .library(name: "VideoEngine", targets: ["VideoEngine"]),
        .library(name: "ThemeEngine", targets: ["ThemeEngine"]),
        .library(name: "AIEngine", targets: ["AIEngine"]),
        .library(name: "BrowserUI", targets: ["BrowserUI"]),
        .library(name: "UI", targets: ["UI"])
    ],
    targets: [
        .target(
            name: "Shared",
            path: "Sources/Shared"
        ),
        .target(
            name: "ThemeEngine",
            dependencies: ["Shared"],
            path: "Sources/ThemeEngine",
            linkerSettings: [
                .linkedFramework("JavaScriptCore"),
                .linkedFramework("AppKit")
            ]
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
            dependencies: ["Shared", "ThemeEngine", "BrowserEngineAdapter", "PrivacyEngine", "NetworkEngine"],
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
            name: "BrowserUI",
            dependencies: ["Shared", "BrowserCore", "MetalEngine", "VideoEngine", "ThemeEngine", "AIEngine", "PrivacyEngine", "NetworkEngine"],
            path: "Sources/BrowserUI",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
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
            dependencies: ["Shared", "BrowserCore", "UI", "BrowserUI", "MetalEngine", "VideoEngine", "ThemeEngine", "AIEngine", "PrivacyEngine", "NetworkEngine"],
            path: "Sources/LunarApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .executableTarget(
            name: "LunarThemeCLI",
            dependencies: ["Shared", "ThemeEngine"],
            path: "Sources/LunarThemeCLI"
        ),
        .testTarget(
            name: "BrowserCoreTests",
            dependencies: ["BrowserCore", "BrowserEngineAdapter", "PrivacyEngine", "NetworkEngine", "Shared", "ThemeEngine", "VideoEngine"],
            path: "Tests/BrowserCoreTests"
        ),
        .testTarget(
            name: "MetalEngineTests",
            dependencies: ["MetalEngine", "Shared"],
            path: "Tests/MetalEngineTests"
        ),
        .testTarget(
            name: "ThemeEngineTests",
            dependencies: ["ThemeEngine", "Shared"],
            path: "Tests/ThemeEngineTests"
        ),
        .testTarget(
            name: "AIEngineTests",
            dependencies: ["AIEngine", "BrowserCore", "Shared"],
            path: "Tests/AIEngineTests"
        )
    ]
)
