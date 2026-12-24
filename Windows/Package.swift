// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LunarWindows",
    products: [
        .library(name: "LunarWindowsCore", targets: ["LunarWindowsCore"]),
        .executable(name: "LunarWindows", targets: ["LunarWindowsApp"])
    ],
    targets: [
        // Pure Foundation cross-platform core (zero Metal, zero WebKit, zero SwiftUI).
        .target(
            name: "LunarWindowsCore",
            path: "Sources/LunarWindowsCore"
        ),
        .executableTarget(
            name: "LunarWindowsApp",
            dependencies: ["LunarWindowsCore"],
            path: "Sources/LunarWindowsApp",
            linkerSettings: [
                .linkedLibrary("User32", .when(platforms: [.windows])),
                .linkedLibrary("Shell32", .when(platforms: [.windows])),
                .linkedLibrary("Kernel32", .when(platforms: [.windows]))
            ]
        ),
        .testTarget(
            name: "LunarWindowsCoreTests",
            dependencies: ["LunarWindowsCore"],
            path: "Tests/LunarWindowsCoreTests"
        )
    ]
)
