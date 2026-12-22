import Foundation
import Shared

public struct ThemeChromePalette: Codable, Equatable, Sendable {
    public let windowBackground: String
    public let toolbarBackground: String
    public let sidebarBackground: String
    public let tabActiveBackground: String
    public let tabInactiveBackground: String
    public let accentColor: String
    public let primaryText: String
    public let secondaryText: String
    public let borderColor: String

    public init(
        windowBackground: String,
        toolbarBackground: String,
        sidebarBackground: String,
        tabActiveBackground: String,
        tabInactiveBackground: String,
        accentColor: String,
        primaryText: String,
        secondaryText: String,
        borderColor: String
    ) {
        self.windowBackground = windowBackground
        self.toolbarBackground = toolbarBackground
        self.sidebarBackground = sidebarBackground
        self.tabActiveBackground = tabActiveBackground
        self.tabInactiveBackground = tabInactiveBackground
        self.accentColor = accentColor
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.borderColor = borderColor
    }
}

public struct ThemeShaderUniforms: Codable, Equatable, Sendable {
    public let casIntensity: Float
    public let darkModeStrength: Float
    public let oledThreshold: Float
    public let tintR: Float
    public let tintG: Float
    public let tintB: Float
    public let contrastBoost: Float

    public init(
        casIntensity: Float = 0.35,
        darkModeStrength: Float = 0.85,
        oledThreshold: Float = 0.08,
        tintR: Float = 1.0,
        tintG: Float = 1.0,
        tintB: Float = 1.0,
        contrastBoost: Float = 1.05
    ) {
        self.casIntensity = casIntensity
        self.darkModeStrength = darkModeStrength
        self.oledThreshold = oledThreshold
        self.tintR = tintR
        self.tintG = tintG
        self.tintB = tintB
        self.contrastBoost = contrastBoost
    }
}

public struct ThemeManifest: Codable, Equatable, Identifiable, Sendable {
    public static let schemaVersion = 1

    public let id: String
    public let name: String
    public let author: String
    public let version: String
    public let description: String
    public let targetDomains: [String]
    public let chromePalette: ThemeChromePalette
    public let oledMode: Bool
    public let shaderUniforms: ThemeShaderUniforms
    public let cssOverrides: String
    public let minMacOSVersion: String
    public let permissions: [String]

    public init(
        id: String,
        name: String,
        author: String,
        version: String,
        description: String,
        targetDomains: [String] = ["*"],
        chromePalette: ThemeChromePalette,
        oledMode: Bool = false,
        shaderUniforms: ThemeShaderUniforms = ThemeShaderUniforms(),
        cssOverrides: String = "",
        minMacOSVersion: String = "26.0",
        permissions: [String] = []
    ) {
        self.id = id
        self.name = name
        self.author = author
        self.version = version
        self.description = description
        self.targetDomains = targetDomains
        self.chromePalette = chromePalette
        self.oledMode = oledMode
        self.shaderUniforms = shaderUniforms
        self.cssOverrides = cssOverrides
        self.minMacOSVersion = minMacOSVersion
        self.permissions = permissions
    }

    public func validate() throws {
        guard !id.trimmingCharacters(in: .whitespaces).isEmpty,
              id.range(of: #"^[a-zA-Z0-9._-]+$"#, options: .regularExpression) != nil else {
            throw LunarError.themeManifestInvalid("Theme id '\(id)' must contain only letters, digits, '.', '_', or '-'.")
        }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw LunarError.themeManifestInvalid("Theme name must not be empty.")
        }
        guard !version.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw LunarError.themeManifestInvalid("Theme version must not be empty.")
        }
        let colors = [
            ("windowBackground", chromePalette.windowBackground),
            ("toolbarBackground", chromePalette.toolbarBackground),
            ("sidebarBackground", chromePalette.sidebarBackground),
            ("tabActiveBackground", chromePalette.tabActiveBackground),
            ("tabInactiveBackground", chromePalette.tabInactiveBackground),
            ("accentColor", chromePalette.accentColor),
            ("primaryText", chromePalette.primaryText),
            ("secondaryText", chromePalette.secondaryText),
            ("borderColor", chromePalette.borderColor)
        ]
        for (field, hex) in colors {
            guard LunarRGBA.fromHex(hex) != nil else {
                throw LunarError.themeManifestInvalid("Invalid hex color '\(hex)' for field '\(field)'.")
            }
        }
        guard !targetDomains.isEmpty else {
            throw LunarError.themeManifestInvalid("targetDomains must contain at least one entry (e.g. '*').")
        }
        for domain in targetDomains {
            if domain.contains("://") || domain.contains(" ") || domain.isEmpty {
                throw LunarError.themeManifestInvalid("Invalid domain entry '\(domain)'.")
            }
        }
        if cssOverrides.utf8.count > 256_000 {
            throw LunarError.themeSecurityViolation("CSS overrides exceed 256 KB limit.")
        }
    }

    public func appliesTo(host: String?) -> Bool {
        if targetDomains.contains("*") { return true }
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        return targetDomains.contains { pattern in
            let p = pattern.lowercased()
            if p.hasPrefix("*.") {
                return host.hasSuffix(String(p.dropFirst()))
            }
            return host == p
        }
    }
}

public struct ThemeContrastReport: Equatable, Sendable {
    public let primaryOnWindowRatio: Double
    public let secondaryOnWindowRatio: Double
    public let accentOnToolbarRatio: Double
    public let passesWCAGAA: Bool
}

public enum ThemeContrastValidator {
    public static func validate(_ palette: ThemeChromePalette) -> ThemeContrastReport {
        let win = LunarRGBA.fromHex(palette.windowBackground) ?? .init(r: 0, g: 0, b: 0)
        let toolbar = LunarRGBA.fromHex(palette.toolbarBackground) ?? win
        let primary = LunarRGBA.fromHex(palette.primaryText) ?? .init(r: 1, g: 1, b: 1)
        let secondary = LunarRGBA.fromHex(palette.secondaryText) ?? .init(r: 0.7, g: 0.7, b: 0.7)
        let accent = LunarRGBA.fromHex(palette.accentColor) ?? .init(r: 0.5, g: 0.5, b: 1)

        let pRatio = primary.contrastRatio(against: win)
        let sRatio = secondary.contrastRatio(against: win)
        let aRatio = accent.contrastRatio(against: toolbar)
        return ThemeContrastReport(
            primaryOnWindowRatio: pRatio,
            secondaryOnWindowRatio: sRatio,
            accentOnToolbarRatio: aRatio,
            passesWCAGAA: pRatio >= 4.5
        )
    }
}
