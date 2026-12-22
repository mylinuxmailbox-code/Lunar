import Foundation
import ThemeEngine

/// Command-line SDK for authoring, compiling, porting, and packing `.lunartheme` archives.
@main
struct LunarThemeCLI {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            exit(1)
        }

        do {
            switch command {
            case "init":
                let name = args.dropFirst().first ?? "my-theme"
                try handleInit(name: name)
            case "build":
                let dir = args.dropFirst().first ?? "."
                try handleBuild(directory: URL(fileURLWithPath: dir))
            case "pack":
                let dir = args.dropFirst().first ?? "."
                let out = args.dropFirst(2).first ?? "\(URL(fileURLWithPath: dir).lastPathComponent).lunartheme"
                try handlePack(directory: URL(fileURLWithPath: dir), output: URL(fileURLWithPath: out))
            case "port":
                guard let jsPath = args.dropFirst().first else {
                    throw NSError(domain: "LunarThemeCLI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Usage: lunar-theme-cli port <theme.js>"])
                }
                try handlePort(jsFile: URL(fileURLWithPath: jsPath))
            default:
                printUsage()
                exit(1)
            }
        } catch {
            FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    static func printUsage() {
        print("""
        lunar-theme-cli — Lunar Theme Compiler & Packager
        Usage:
          lunar-theme-cli init [dir]          Scaffold a new theme project
          lunar-theme-cli build [dir]         Compile theme.js -> compiled Swift/CSS + manifest.json
          lunar-theme-cli port <theme.js>     Validate & transpile a JS theme definition
          lunar-theme-cli pack [dir] [out]    Build and pack into a .lunartheme archive
        """)
    }

    static func handleInit(name: String) throws {
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: name)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let sampleJS = """
        const accent = chroma('#A855F7');
        const base = chroma('#0D0914');

        LunarThemeSDK.defineTheme({
            id: 'com.example.\(name.lowercased().replacingOccurrences(of: " ", with: "-"))',
            name: '\(name)',
            author: 'Theme Author',
            version: '1.0.0',
            description: 'Custom Lunar theme generated with lunar-theme-cli',
            targetDomains: ['*'],
            oledMode: true,
            chromePalette: {
                windowBackground: base.hex(),
                toolbarBackground: base.brighten(0.5).hex(),
                sidebarBackground: base.darken(0.3).hex(),
                tabActiveBackground: base.mix(accent, 0.2).hex(),
                tabInactiveBackground: base.hex(),
                accentColor: accent.hex(),
                primaryText: '#F5F5F7',
                secondaryText: '#A1A1AA',
                borderColor: '#27272A'
            },
            shaderUniforms: {
                casIntensity: 0.35,
                darkModeStrength: 0.9,
                oledThreshold: 0.08,
                tintR: 1.0,
                tintG: 0.98,
                tintB: 1.0,
                contrastBoost: 1.05
            },
            cssOverrides: 'body { color-scheme: dark; }'
        });
        """
        try sampleJS.write(to: dir.appendingPathComponent("theme.js"), atomically: true, encoding: .utf8)
        print("Initialized theme template in \(dir.path)/theme.js")
    }

    static func handleBuild(directory: URL) throws {
        let fm = FileManager.default
        let jsURL = directory.appendingPathComponent("theme.js")
        let cssURL = directory.appendingPathComponent("override.css")
        let themeJS = try String(contentsOf: jsURL, encoding: .utf8)
        let extraCSS = (try? String(contentsOf: cssURL, encoding: .utf8)) ?? ""

        let compiler = ThemeCompiler()
        let output = try compiler.compile(themeJS: themeJS, extraCSS: extraCSS)

        let compiledDir = directory.appendingPathComponent("compiled", isDirectory: true)
        try fm.createDirectory(at: compiledDir, withIntermediateDirectories: true)

        let manifestData = try JSONEncoder().encode(output.manifest)
        try manifestData.write(to: directory.appendingPathComponent("manifest.json"))
        try output.generatedSwift.write(to: compiledDir.appendingPathComponent("ThemeGenerated.swift"), atomically: true, encoding: .utf8)
        try output.generatedShaderUniformsSwift.write(to: compiledDir.appendingPathComponent("ShaderUniforms.swift"), atomically: true, encoding: .utf8)
        try output.generatedCSS.write(to: compiledDir.appendingPathComponent("override.css"), atomically: true, encoding: .utf8)

        let report = ThemeContrastValidator.validate(output.manifest.chromePalette)
        print("Compiled '\(output.manifest.name)' v\(output.manifest.version) — WCAG AA contrast: \(report.passesWCAGAA ? "PASS" : "WARN") (\(String(format: "%.2f:1", report.primaryOnWindowRatio)))")
    }

    static func handlePort(jsFile: URL) throws {
        let themeJS = try String(contentsOf: jsFile, encoding: .utf8)
        let output = try ThemeCompiler().compile(themeJS: themeJS)
        print(output.generatedSwift)
    }

    static func handlePack(directory: URL, output: URL) throws {
        try handleBuild(directory: directory)
        try ThemeArchive.pack(sourceDirectory: directory, outputArchive: output)
        print("Packed .lunartheme archive: \(output.path)")
    }
}
