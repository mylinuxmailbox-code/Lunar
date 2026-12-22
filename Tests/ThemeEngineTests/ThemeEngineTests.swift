import Foundation
import Shared
import Testing
import ThemeEngine

@Suite("ThemeEngine Tests")
struct ThemeEngineTests {

    @Test("ThemeCompiler deterministically compiles JS with chroma shims into Swift & CSS")
    func themeCompilerDeterministic() throws {
        let js = """
        const base = chroma('#0D0914');
        const accent = chroma('#A855F7');
        ProFariThemeSDK.defineTheme({
            id: 'com.test.obsidian',
            name: 'Test Obsidian',
            author: 'Tester',
            version: '1.0.0',
            description: 'Unit test theme',
            targetDomains: ['*'],
            oledMode: true,
            chromePalette: {
                windowBackground: base.hex(),
                toolbarBackground: base.brighten(0.5).hex(),
                sidebarBackground: base.darken(0.2).hex(),
                tabActiveBackground: base.mix(accent, 0.25).hex(),
                tabInactiveBackground: base.hex(),
                accentColor: accent.hex(),
                primaryText: '#F5F5F7',
                secondaryText: '#A1A1AA',
                borderColor: '#27272A'
            },
            shaderUniforms: { casIntensity: 0.4, darkModeStrength: 0.9, oledThreshold: 0.08, tintR: 1, tintG: 1, tintB: 1, contrastBoost: 1.05 }
        });
        """
        let compiler = ThemeCompiler()
        let out1 = try compiler.compile(themeJS: js)
        let out2 = try compiler.compile(themeJS: js)
        #expect(out1 == out2)
        #expect(out1.generatedSwift.contains("struct ComTestObsidianTheme"))
        #expect(out1.generatedCSS.contains("#000000"))
    }

    @Test("ThemeCompiler rejects unsafe dynamic JavaScript constructs")
    func themeCompilerRejectsUnsafeJS() {
        let compiler = ThemeCompiler()
        #expect(throws: LunarError.self) {
            _ = try compiler.compile(themeJS: "fetch('https://evil.example');")
        }
        #expect(throws: LunarError.self) {
            _ = try compiler.compile(themeJS: "eval('1+1');")
        }
    }

    @Test("ThemeArchive blocks path traversal attacks")
    func themeArchivePathTraversalProtection() {
        #expect(throws: LunarError.self) {
            try ThemeArchive.validateRelativePath("../etc/passwd")
        }
        #expect(throws: LunarError.self) {
            try ThemeArchive.validateRelativePath("/absolute/path")
        }
        #expect(throws: Never.self) {
            try ThemeArchive.validateRelativePath("compiled/override.css")
        }
    }

    @Test("Built-in starter themes pass WCAG AA contrast validation")
    @MainActor
    func builtInThemesContrast() {
        #expect(ThemeManager.builtInThemes.count == 4)
        for theme in ThemeManager.builtInThemes {
            let report = ThemeContrastValidator.validate(theme.manifest.chromePalette)
            #expect(report.passesWCAGAA == true)
        }
    }

    @Test("ThemeCompiler supports both LunarThemeSDK and legacy ProFariThemeSDK, and archive extensions")
    func lunarSDKAndLegacySupport() throws {
        let lunarJS = """
        LunarThemeSDK.defineTheme({
            id: 'com.lunar.test',
            name: 'Lunar Test',
            version: '1.0.0',
            chromePalette: {
                windowBackground: '#0A0A10',
                toolbarBackground: '#12121A',
                sidebarBackground: '#0E0E14',
                tabActiveBackground: '#1E1A2E',
                tabInactiveBackground: '#101018',
                accentColor: '#A855F7',
                primaryText: '#F5F5F7',
                secondaryText: '#A1A1AA',
                borderColor: '#272736'
            }
        });
        """
        let compiled = try ThemeCompiler().compile(themeJS: lunarJS)
        #expect(compiled.generatedSwift.contains("LunarThemeDefinition"))
        #expect(compiled.generatedCSS.contains("--lunar-accent"))
        #expect(ThemeArchive.isSupportedArchive(URL(fileURLWithPath: "/tmp/a.lunartheme")) == true)
        #expect(ThemeArchive.isSupportedArchive(URL(fileURLWithPath: "/tmp/b.profaritheme")) == true)
        #expect(ThemeArchive.isSupportedArchive(URL(fileURLWithPath: "/tmp/c.zip")) == false)
    }

    @Test("LunarThemeTokens derives complete dark and light semantic tokens with contrast")
    @MainActor
    func semanticThemeTokens() {
        let manager = ThemeManager()
        let midnight = manager.themes.first(where: { $0.id == "lunar-midnight" })!
        let paper = manager.themes.first(where: { $0.id == "lunar-paper" })!
        let darkTokens = LunarThemeTokens.derive(from: midnight.manifest)
        let lightTokens = LunarThemeTokens.derive(from: paper.manifest)

        #expect(darkTokens.isDark == true)
        #expect(lightTokens.isDark == false)
        #expect(manager.resolveTheme(for: .light).id == "lunar-paper")
        #expect(manager.resolveTheme(for: .dark).id == "lunar-midnight")
        #expect(darkTokens.primaryText.contrastRatio(against: darkTokens.windowBackground) >= 4.5)
        #expect(lightTokens.primaryText.contrastRatio(against: lightTokens.windowBackground) >= 4.5)
        #expect(midnight.manifest.chromePalette.windowBackground == "#0B0D17")
        #expect(midnight.manifest.chromePalette.accentColor == "#A855F7")
        #expect(darkTokens.accentSecondary.hexString != darkTokens.accentPrimary.hexString)
    }
}
