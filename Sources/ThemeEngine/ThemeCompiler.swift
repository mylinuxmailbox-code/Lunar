import Foundation
import JavaScriptCore
import Shared

public struct CompiledThemeOutput: Equatable, Sendable {
    public let manifest: ThemeManifest
    public let generatedSwift: String
    public let generatedShaderUniformsSwift: String
    public let generatedCSS: String
}

/// Deterministic JavaScript-to-Swift theme compiler backed by a restricted `JavaScriptCore` context.
/// Provides compatibility shims for `chroma`, `culori`, and `tinycolor2`, validates manifests,
/// and rejects unsupported or unsafe dynamic constructs.
public final class ThemeCompiler {
    public static let maxScriptBytes = 256_000

    public init() {}

    /// Evaluates a `theme.js` source file using `LunarThemeSDK.defineTheme(...)` (or legacy `ProFariThemeSDK.defineTheme(...)`) and compiles it
    /// into deterministic Swift source, shader uniform Swift source, and normalized CSS.
    public func compile(themeJS: String, extraCSS: String = "") throws -> CompiledThemeOutput {
        guard themeJS.utf8.count <= Self.maxScriptBytes else {
            throw LunarError.themeSecurityViolation("theme.js exceeds \(Self.maxScriptBytes) bytes.")
        }

        // Reject clearly unsupported/dangerous dynamic patterns in untrusted theme scripts.
        let forbiddenTokens = ["eval(", "new Function", "XMLHttpRequest", "fetch(", "WebSocket("]
        for token in forbiddenTokens {
            if themeJS.contains(token) {
                throw LunarError.themeCompilationFailed("Unsupported dynamic construct '\(token)' in theme.js.")
            }
        }

        guard let context = JSContext() else {
            throw LunarError.themeCompilationFailed("Failed to initialize JavaScriptCore context.")
        }

        var jsExceptionMessage: String?
        context.exceptionHandler = { _, exception in
            jsExceptionMessage = exception?.toString() ?? "Unknown JavaScript error"
        }

        context.evaluateScript(Self.sdkShimScript)
        if let err = jsExceptionMessage {
            throw LunarError.themeCompilationFailed("SDK shim error: \(err)")
        }

        context.evaluateScript(themeJS)
        if let err = jsExceptionMessage {
            throw LunarError.themeCompilationFailed("JavaScript error: \(err)")
        }

        guard let jsonValue = context.evaluateScript("globalThis.__lunarExtractThemeJSON()"),
              let jsonString = jsonValue.toString(),
              jsonString != "undefined",
              !jsonString.isEmpty else {
            throw LunarError.themeCompilationFailed("theme.js did not invoke LunarThemeSDK.defineTheme({...}).")
        }

        let manifest: ThemeManifest
        do {
            manifest = try JSONDecoder().decode(ThemeManifest.self, from: Data(jsonString.utf8))
        } catch {
            throw LunarError.themeManifestInvalid("Failed to decode theme manifest: \(error.localizedDescription)")
        }

        try manifest.validate()

        let mergedCSS = Self.buildCSS(manifest: manifest, extraCSS: extraCSS)
        let generatedSwift = Self.generateSwiftTheme(manifest: manifest, css: mergedCSS)
        let generatedUniforms = Self.generateShaderUniformsSwift(manifest: manifest)

        return CompiledThemeOutput(
            manifest: manifest,
            generatedSwift: generatedSwift,
            generatedShaderUniformsSwift: generatedUniforms,
            generatedCSS: mergedCSS
        )
    }

    public static func buildCSS(manifest: ThemeManifest, extraCSS: String = "") -> String {
        let p = manifest.chromePalette
        let oledRule = manifest.oledMode ? """
        html, body {
            background-color: #000000 !important;
        }
        """ : ""

        return """
        /* Generated deterministically by Lunar ThemeCompiler — \(manifest.name) v\(manifest.version) */
        :root {
            --lunar-bg: \(p.windowBackground);
            --lunar-surface: \(p.toolbarBackground);
            --lunar-sidebar: \(p.sidebarBackground);
            --lunar-accent: \(p.accentColor);
            --lunar-text: \(p.primaryText);
            --lunar-text-secondary: \(p.secondaryText);
            --lunar-border: \(p.borderColor);
        }
        \(oledRule)
        \(manifest.cssOverrides)
        \(extraCSS)
        """.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    public static func generateSwiftTheme(manifest: ThemeManifest, css: String) -> String {
        let typeName = swiftIdentifier(from: manifest.id)
        let p = manifest.chromePalette
        let escapedCSS = css.replacingOccurrences(of: "\"\"\"", with: "\\\"\\\"\\\"")
        return """
        // Generated deterministically by Lunar ThemeCompiler. Do not edit manually.
        import ThemeEngine

        public struct \(typeName)Theme: LunarThemeDefinition {
            public let id = \(swiftStringLiteral(manifest.id))
            public let name = \(swiftStringLiteral(manifest.name))
            public let version = \(swiftStringLiteral(manifest.version))
            public let oledMode = \(manifest.oledMode ? "true" : "false")
            public let chromePalette = ThemeChromePalette(
                windowBackground: \(swiftStringLiteral(p.windowBackground)),
                toolbarBackground: \(swiftStringLiteral(p.toolbarBackground)),
                sidebarBackground: \(swiftStringLiteral(p.sidebarBackground)),
                tabActiveBackground: \(swiftStringLiteral(p.tabActiveBackground)),
                tabInactiveBackground: \(swiftStringLiteral(p.tabInactiveBackground)),
                accentColor: \(swiftStringLiteral(p.accentColor)),
                primaryText: \(swiftStringLiteral(p.primaryText)),
                secondaryText: \(swiftStringLiteral(p.secondaryText)),
                borderColor: \(swiftStringLiteral(p.borderColor))
            )
            public let shaderUniforms = \(typeName)ShaderUniforms.value
            public let overrideCSS = \"\"\"
        \(escapedCSS)
        \"\"\"
            public init() {}
        }
        """
    }

    public static func generateShaderUniformsSwift(manifest: ThemeManifest) -> String {
        let typeName = swiftIdentifier(from: manifest.id)
        let u = manifest.shaderUniforms
        return """
        // Generated deterministically by Lunar ThemeCompiler. Do not edit manually.
        import ThemeEngine

        public enum \(typeName)ShaderUniforms {
            public static let value = ThemeShaderUniforms(
                casIntensity: \(u.casIntensity),
                darkModeStrength: \(u.darkModeStrength),
                oledThreshold: \(u.oledThreshold),
                tintR: \(u.tintR),
                tintG: \(u.tintG),
                tintB: \(u.tintB),
                contrastBoost: \(u.contrastBoost)
            )
        }
        """
    }

    private static func swiftIdentifier(from id: String) -> String {
        let parts = id.split { !$0.isLetter && !$0.isNumber }
        let camel = parts.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return camel.isEmpty ? "Compiled" : camel
    }

    private static func swiftStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    /// Minimal, safe JS SDK + color-library shims (`chroma`, `culori`, `tinycolor`).
    private static let sdkShimScript = """
    (function() {
        'use strict';
        let captured = null;

        function clamp(v, lo, hi) { return Math.min(Math.max(v, lo), hi); }
        function hexToRgb(hex) {
            let h = String(hex || '#000000').replace(/^#/, '');
            if (h.length === 3) { h = h.split('').map(c => c + c).join(''); }
            const n = parseInt(h, 16);
            if (isNaN(n)) { return [0, 0, 0]; }
            return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
        }
        function rgbToHex(r, g, b) {
            const toH = x => clamp(Math.round(x), 0, 255).toString(16).padStart(2, '0').toUpperCase();
            return '#' + toH(r) + toH(g) + toH(b);
        }
        function makeColor(hex) {
            const rgb = hexToRgb(hex);
            return {
                hex: function() { return rgbToHex(rgb[0], rgb[1], rgb[2]); },
                toHexString: function() { return rgbToHex(rgb[0], rgb[1], rgb[2]); },
                darken: function(amount) {
                    const f = 1 - clamp((amount || 1) * 0.15, 0, 0.95);
                    return makeColor(rgbToHex(rgb[0] * f, rgb[1] * f, rgb[2] * f));
                },
                brighten: function(amount) {
                    const f = clamp((amount || 1) * 0.15, 0, 0.95);
                    return makeColor(rgbToHex(rgb[0] + (255 - rgb[0]) * f, rgb[1] + (255 - rgb[1]) * f, rgb[2] + (255 - rgb[2]) * f));
                },
                mix: function(other, ratio) {
                    const o = hexToRgb(typeof other === 'string' ? other : other.hex());
                    const t = clamp(ratio === undefined ? 0.5 : ratio, 0, 1);
                    return makeColor(rgbToHex(
                        rgb[0] + (o[0] - rgb[0]) * t,
                        rgb[1] + (o[1] - rgb[1]) * t,
                        rgb[2] + (o[2] - rgb[2]) * t
                    ));
                }
            };
        }

        globalThis.chroma = function(hex) { return makeColor(hex); };
        globalThis.tinycolor = function(hex) { return makeColor(hex); };
        globalThis.culori = {
            formatHex: function(input) {
                if (typeof input === 'string') { return makeColor(input).hex(); }
                if (input && typeof input.r === 'number') { return rgbToHex(input.r * 255, input.g * 255, input.b * 255); }
                return '#000000';
            }
        };

        globalThis.LunarThemeSDK = {
            defineTheme: function(def) {
                if (!def || typeof def !== 'object') {
                    throw new Error('defineTheme expects an object');
                }
                const palette = def.chromePalette || {};
                const uniforms = def.shaderUniforms || {};
                captured = {
                    id: String(def.id || ''),
                    name: String(def.name || ''),
                    author: String(def.author || 'Unknown'),
                    version: String(def.version || '1.0.0'),
                    description: String(def.description || ''),
                    targetDomains: Array.isArray(def.targetDomains) ? def.targetDomains.map(String) : ['*'],
                    chromePalette: {
                        windowBackground: makeColor(palette.windowBackground || '#0A0A0C').hex(),
                        toolbarBackground: makeColor(palette.toolbarBackground || '#121216').hex(),
                        sidebarBackground: makeColor(palette.sidebarBackground || '#0E0E12').hex(),
                        tabActiveBackground: makeColor(palette.tabActiveBackground || '#1C1C24').hex(),
                        tabInactiveBackground: makeColor(palette.tabInactiveBackground || '#111115').hex(),
                        accentColor: makeColor(palette.accentColor || '#A855F7').hex(),
                        primaryText: makeColor(palette.primaryText || '#F4F4F6').hex(),
                        secondaryText: makeColor(palette.secondaryText || '#A1A1AA').hex(),
                        borderColor: makeColor(palette.borderColor || '#27272A').hex()
                    },
                    oledMode: Boolean(def.oledMode),
                    shaderUniforms: {
                        casIntensity: Number(uniforms.casIntensity ?? 0.35),
                        darkModeStrength: Number(uniforms.darkModeStrength ?? 0.85),
                        oledThreshold: Number(uniforms.oledThreshold ?? 0.08),
                        tintR: Number(uniforms.tintR ?? 1.0),
                        tintG: Number(uniforms.tintG ?? 1.0),
                        tintB: Number(uniforms.tintB ?? 1.0),
                        contrastBoost: Number(uniforms.contrastBoost ?? 1.05)
                    },
                    cssOverrides: String(def.cssOverrides || ''),
                    minMacOSVersion: String(def.minMacOSVersion || '26.0'),
                    permissions: Array.isArray(def.permissions) ? def.permissions.map(String) : []
                };
                return captured;
            }
        };

        // Legacy compatibility alias for .profaritheme scripts
        globalThis.ProFariThemeSDK = globalThis.LunarThemeSDK;

        globalThis.__lunarExtractThemeJSON = function() {
            return captured ? JSON.stringify(captured) : '';
        };
    })();
    """
}
