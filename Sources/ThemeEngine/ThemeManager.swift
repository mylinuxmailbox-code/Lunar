import Foundation
import Shared

/// Built-in curated themes (Dark + Light + OLED) and installed `.lunartheme` / `.profaritheme` management.
@MainActor
public final class ThemeManager: ObservableObject {
    @Published private(set) public var themes: [InstalledTheme] = []
    @Published public var activeThemeID: String {
        didSet {
            activeTokens = LunarThemeTokens.derive(from: activeTheme.manifest)
        }
    }
    @Published private(set) public var activeTokens: LunarThemeTokens

    private let installer: ThemeInstaller

    public init(installer: ThemeInstaller = ThemeInstaller(), initialThemeID: String? = nil) {
        self.installer = installer
        let builtIns = Self.builtInThemes
        let userInstalled = installer.loadInstalledThemes()
        let all = builtIns + userInstalled
        self.themes = all

        let chosenID: String
        if let initialThemeID, all.contains(where: { $0.id == initialThemeID }) {
            chosenID = initialThemeID
        } else {
            chosenID = builtIns.first?.id ?? "lunar-midnight"
        }
        self.activeThemeID = chosenID
        let initialTheme = all.first(where: { $0.id == chosenID }) ?? builtIns[0]
        self.activeTokens = LunarThemeTokens.derive(from: initialTheme.manifest)
    }

    public var activeTheme: InstalledTheme {
        themes.first(where: { $0.id == activeThemeID }) ?? Self.builtInThemes[0]
    }

    public func selectTheme(id: String) {
        if themes.contains(where: { $0.id == id }) {
            activeThemeID = id
        }
    }

    public func resolveTheme(for appearance: AppearanceMode) -> InstalledTheme {
        switch appearance {
        case .system:
            return activeTheme
        case .dark:
            if LunarThemeTokens.derive(from: activeTheme.manifest).isDark {
                return activeTheme
            }
            return Self.builtInThemes.first(where: { $0.id == "lunar-midnight" }) ?? Self.builtInThemes[0]
        case .light:
            if !LunarThemeTokens.derive(from: activeTheme.manifest).isDark {
                return activeTheme
            }
            return Self.builtInThemes.first(where: { $0.id == "lunar-paper" }) ?? Self.builtInThemes[0]
        }
    }

    @discardableResult
    public func installArchive(at url: URL) throws -> InstalledTheme {
        let installed = try installer.install(archiveURL: url)
        themes.removeAll { $0.id == installed.id && !$0.isBuiltIn }
        themes.append(installed)
        activeThemeID = installed.id
        return installed
    }

    public func removeTheme(id: String) throws {
        guard let target = themes.first(where: { $0.id == id }), !target.isBuiltIn else { return }
        try installer.remove(themeID: id)
        themes.removeAll { $0.id == id }
        if activeThemeID == id {
            activeThemeID = Self.builtInThemes[0].id
        }
    }

    public static let builtInThemes: [InstalledTheme] = [
        // 1. Lunar Signature — Midnight navy foundation, deep indigo surfaces, #A855F7 / #A882FF accents
        makeBuiltIn(ThemeManifest(
            id: "lunar-midnight",
            name: "Lunar Midnight",
            author: "Lunar Team",
            version: "1.0.0",
            description: "Midnight navy foundation with deep indigo surfaces and violet accents.",
            chromePalette: ThemeChromePalette(
                windowBackground: "#0B0D17",
                toolbarBackground: "#111424",
                sidebarBackground: "#0E1120",
                tabActiveBackground: "#1B2038",
                tabInactiveBackground: "#121528",
                accentColor: "#A855F7",
                primaryText: "#F2F3F8",
                secondaryText: "#9CA2B8",
                borderColor: "#222742"
            ),
            oledMode: false,
            shaderUniforms: ThemeShaderUniforms(casIntensity: 0.30, darkModeStrength: 0.85, oledThreshold: 0.03, tintR: 0.98, tintG: 0.97, tintB: 1.0, contrastBoost: 1.03),
            cssOverrides: "body { color-scheme: dark; }"
        )),
        // 2. True-black OLED
        makeBuiltIn(ThemeManifest(
            id: "lunar-oled-obsidian",
            name: "OLED Obsidian",
            author: "Lunar Team",
            version: "1.0.0",
            description: "True-black OLED surfaces with restrained amethyst highlights.",
            chromePalette: ThemeChromePalette(
                windowBackground: "#000000",
                toolbarBackground: "#0A0A0D",
                sidebarBackground: "#060608",
                tabActiveBackground: "#1A1822",
                tabInactiveBackground: "#0A0A0D",
                accentColor: "#A78BFA",
                primaryText: "#F4F4F6",
                secondaryText: "#9A9AA8",
                borderColor: "#1F1E28"
            ),
            oledMode: true,
            shaderUniforms: ThemeShaderUniforms(casIntensity: 0.35, darkModeStrength: 0.95, oledThreshold: 0.09, tintR: 0.98, tintG: 0.97, tintB: 1.0, contrastBoost: 1.06),
            cssOverrides: "body { color-scheme: dark; }"
        )),
        // 3. Clean warm light theme (Paper)
        makeBuiltIn(ThemeManifest(
            id: "lunar-paper",
            name: "Lunar Paper",
            author: "Lunar Team",
            version: "1.0.0",
            description: "Calm daylight chrome with crisp hairline borders and ink typography.",
            chromePalette: ThemeChromePalette(
                windowBackground: "#F5F6F8",
                toolbarBackground: "#FFFFFF",
                sidebarBackground: "#EFF1F5",
                tabActiveBackground: "#FFFFFF",
                tabInactiveBackground: "#E6E9EF",
                accentColor: "#6D56D9",
                primaryText: "#16181F",
                secondaryText: "#555A6B",
                borderColor: "#D8DCE5"
            ),
            oledMode: false,
            shaderUniforms: ThemeShaderUniforms(casIntensity: 0.22, darkModeStrength: 0.0, oledThreshold: 0.0, tintR: 1.0, tintG: 1.0, tintB: 1.0, contrastBoost: 1.0),
            cssOverrides: "body { color-scheme: light; }"
        )),
        // 4. Cool polar slate dark
        makeBuiltIn(ThemeManifest(
            id: "nordic-frost",
            name: "Nordic Frost",
            author: "Lunar Team",
            version: "1.0.0",
            description: "Muted polar slate with glacier-cyan highlights.",
            chromePalette: ThemeChromePalette(
                windowBackground: "#1F242D",
                toolbarBackground: "#252B36",
                sidebarBackground: "#212731",
                tabActiveBackground: "#303846",
                tabInactiveBackground: "#252B36",
                accentColor: "#78B7CA",
                primaryText: "#E8EDF3",
                secondaryText: "#9CA7B8",
                borderColor: "#333B49"
            ),
            oledMode: false,
            shaderUniforms: ThemeShaderUniforms(casIntensity: 0.28, darkModeStrength: 0.80, oledThreshold: 0.02, tintR: 0.96, tintG: 0.98, tintB: 1.0, contrastBoost: 1.02),
            cssOverrides: "body { color-scheme: dark; }"
        ))
    ]

    private static func makeBuiltIn(_ manifest: ThemeManifest) -> InstalledTheme {
        InstalledTheme(manifest: manifest, overrideCSS: ThemeCompiler.buildCSS(manifest: manifest), isBuiltIn: true)
    }
}
