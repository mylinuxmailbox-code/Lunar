import Foundation
import Shared

/// Semantic color and surface tokens derived from a `ThemeManifest` and resolved appearance.
/// Drives every native Lunar window, toolbar, sidebar, tab, omnibox, card, and menu consistently.
public struct LunarThemeTokens: Equatable, Sendable {
    public let themeID: String
    public let themeName: String
    public let isDark: Bool
    public let oledMode: Bool

    // Surfaces
    public let windowBackground: LunarRGBA
    public let toolbarBackground: LunarRGBA
    public let sidebarBackground: LunarRGBA
    public let contentViewportBackground: LunarRGBA
    public let elevatedSurface: LunarRGBA
    public let urlBarBackground: LunarRGBA
    public let tabActiveBackground: LunarRGBA
    public let tabInactiveBackground: LunarRGBA

    // Text
    public let primaryText: LunarRGBA
    public let secondaryText: LunarRGBA
    public let mutedText: LunarRGBA

    // Borders & Separators
    public let borderSubtle: LunarRGBA
    public let borderStrong: LunarRGBA
    public let separator: LunarRGBA

    // Accent & Interaction
    public let accentPrimary: LunarRGBA
    public let accentSecondary: LunarRGBA
    public let accentSoftFill: LunarRGBA
    public let focusRing: LunarRGBA
    public let hoverFill: LunarRGBA
    public let pressedFill: LunarRGBA

    // Status
    public let destructive: LunarRGBA
    public let warning: LunarRGBA
    public let success: LunarRGBA

    public static func derive(from manifest: ThemeManifest) -> LunarThemeTokens {
        let p = manifest.chromePalette
        let win = LunarRGBA.fromHex(p.windowBackground) ?? .init(r: 0.06, g: 0.06, b: 0.09)
        let isDark = win.relativeLuminance < 0.45

        let toolbar = LunarRGBA.fromHex(p.toolbarBackground) ?? win
        let sidebar = LunarRGBA.fromHex(p.sidebarBackground) ?? win
        let tabActive = LunarRGBA.fromHex(p.tabActiveBackground) ?? toolbar
        let tabInactive = LunarRGBA.fromHex(p.tabInactiveBackground) ?? sidebar
        let accent = LunarRGBA.fromHex(p.accentColor) ?? .init(r: 0.659, g: 0.333, b: 0.969) // #A855F7
        let accentSecondary = isDark
            ? blend(accent, with: .init(r: 0.659, g: 0.510, b: 1.0), amount: 0.65) // #A882FF harmony
            : blend(accent, with: .init(r: 0.32, g: 0.24, b: 0.72), amount: 0.25)
        let primary = LunarRGBA.fromHex(p.primaryText) ?? (isDark ? .init(r: 0.95, g: 0.95, b: 0.97) : .init(r: 0.09, g: 0.10, b: 0.13))
        let secondary = LunarRGBA.fromHex(p.secondaryText) ?? (isDark ? .init(r: 0.64, g: 0.65, b: 0.72) : .init(r: 0.36, g: 0.38, b: 0.45))
        let border = LunarRGBA.fromHex(p.borderColor) ?? (isDark ? .init(r: 0.18, g: 0.18, b: 0.24) : .init(r: 0.84, g: 0.85, b: 0.89))

        let elevated = isDark ? blend(toolbar, with: .init(r: 1, g: 1, b: 1), amount: 0.05)
                              : blend(toolbar, with: .init(r: 1, g: 1, b: 1), amount: 0.60)
        let urlBar = isDark ? blend(win, with: toolbar, amount: 0.55)
                            : blend(win, with: .init(r: 0, g: 0, b: 0), amount: 0.035)
        let viewport = isDark ? blend(win, with: .init(r: 0, g: 0, b: 0), amount: 0.25)
                              : .init(r: 1, g: 1, b: 1)
        let muted = blend(secondary, with: win, amount: 0.32)
        let borderStrong = isDark ? blend(border, with: .init(r: 1, g: 1, b: 1), amount: 0.14)
                                  : blend(border, with: .init(r: 0, g: 0, b: 0), amount: 0.14)
        let sep = LunarRGBA(r: border.r, g: border.g, b: border.b, a: isDark ? 0.65 : 0.75)

        let hover = isDark ? LunarRGBA(r: 1, g: 1, b: 1, a: 0.065) : LunarRGBA(r: 0, g: 0, b: 0, a: 0.05)
        let pressed = isDark ? LunarRGBA(r: 1, g: 1, b: 1, a: 0.11) : LunarRGBA(r: 0, g: 0, b: 0, a: 0.09)
        let accentSoft = LunarRGBA(r: accent.r, g: accent.g, b: accent.b, a: isDark ? 0.20 : 0.14)
        let focus = LunarRGBA(r: accent.r, g: accent.g, b: accent.b, a: 0.60)

        let destructive = isDark ? LunarRGBA(r: 0.96, g: 0.38, b: 0.40) : LunarRGBA(r: 0.84, g: 0.20, b: 0.24)
        let warning = isDark ? LunarRGBA(r: 0.96, g: 0.71, b: 0.26) : LunarRGBA(r: 0.78, g: 0.49, b: 0.05)
        let success = isDark ? LunarRGBA(r: 0.32, g: 0.82, b: 0.56) : LunarRGBA(r: 0.12, g: 0.58, b: 0.35)

        return LunarThemeTokens(
            themeID: manifest.id,
            themeName: manifest.name,
            isDark: isDark,
            oledMode: manifest.oledMode,
            windowBackground: win,
            toolbarBackground: toolbar,
            sidebarBackground: sidebar,
            contentViewportBackground: viewport,
            elevatedSurface: elevated,
            urlBarBackground: urlBar,
            tabActiveBackground: tabActive,
            tabInactiveBackground: tabInactive,
            primaryText: primary,
            secondaryText: secondary,
            mutedText: muted,
            borderSubtle: border,
            borderStrong: borderStrong,
            separator: sep,
            accentPrimary: accent,
            accentSecondary: accentSecondary,
            accentSoftFill: accentSoft,
            focusRing: focus,
            hoverFill: hover,
            pressedFill: pressed,
            destructive: destructive,
            warning: warning,
            success: success
        )
    }

    private static func blend(_ a: LunarRGBA, with b: LunarRGBA, amount t: Double) -> LunarRGBA {
        let k = min(max(t, 0), 1)
        return LunarRGBA(
            r: a.r + (b.r - a.r) * k,
            g: a.g + (b.g - a.g) * k,
            b: a.b + (b.b - a.b) * k,
            a: a.a + (b.a - a.a) * k
        )
    }
}
