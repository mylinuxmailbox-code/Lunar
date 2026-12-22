import Shared
import SwiftUI
import ThemeEngine

// MARK: - Color Bridge

public extension LunarRGBA {
    var swiftUIColor: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

// MARK: - Design System Constants

public enum LunarDesign {
    public enum Spacing {
        public static let xxs: CGFloat = 4
        public static let xs: CGFloat = 6
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
        public static let xl: CGFloat = 24
        public static let xxl: CGFloat = 32
    }

    public enum Radius {
        public static let sm: CGFloat = 6
        public static let md: CGFloat = 9
        public static let lg: CGFloat = 12
        public static let xl: CGFloat = 16
        public static let pill: CGFloat = 999
    }

    public enum Size {
        public static let toolbarHeight: CGFloat = 42
        public static let tabBarHeight: CGFloat = 36
        public static let sidebarExpandedWidth: CGFloat = 236
        public static let sidebarCompactWidth: CGFloat = 54
        public static let iconButton: CGFloat = 28
        public static let viewportInset: CGFloat = 6
    }

    public enum Motion {
        public static func transition(reduceMotion: Bool, operatingMode: OperatingMode) -> Animation? {
            if reduceMotion || operatingMode == .eco { return nil }
            return .easeOut(duration: 0.18)
        }

        public static func snappy(reduceMotion: Bool, operatingMode: OperatingMode) -> Animation? {
            if reduceMotion || operatingMode == .eco { return nil }
            return .easeInOut(duration: 0.14)
        }

        public static func onboarding(reduceMotion: Bool) -> Animation? {
            if reduceMotion { return nil }
            return .easeOut(duration: 0.24)
        }
    }
}

// MARK: - Reusable Native Components

public struct LunarIconButton: View {
    let systemName: String
    let tokens: LunarThemeTokens
    var isActive: Bool = false
    var isDisabled: Bool = false
    let helpText: String
    let action: () -> Void

    public init(
        systemName: String,
        tokens: LunarThemeTokens,
        isActive: Bool = false,
        isDisabled: Bool = false,
        helpText: String,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.tokens = tokens
        self.isActive = isActive
        self.isDisabled = isDisabled
        self.helpText = helpText
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? tokens.accentPrimary.swiftUIColor : tokens.secondaryText.swiftUIColor)
                .frame(width: LunarDesign.Size.iconButton, height: LunarDesign.Size.iconButton)
                .background(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                        .fill(isActive ? tokens.accentSoftFill.swiftUIColor : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.35 : 1.0)
        .help(helpText)
        .contentShape(Rectangle())
    }
}

/// Renders a miniature live preview of real Lunar chrome (sidebar, omnibox, tab pill, content card)
/// so users pick themes by seeing actual component contrast rather than raw swatches.
public struct LunarThemePreviewCard: View {
    let theme: InstalledTheme
    let isSelected: Bool
    let action: () -> Void

    public init(theme: InstalledTheme, isSelected: Bool, action: @escaping () -> Void) {
        self.theme = theme
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let t = LunarThemeTokens.derive(from: theme.manifest)
        Button(action: action) {
            VStack(alignment: .leading, spacing: LunarDesign.Spacing.sm) {
                // Miniature browser chrome
                HStack(spacing: 4) {
                    // Mini sidebar
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3) {
                            Circle().fill(t.destructive.swiftUIColor.opacity(0.85)).frame(width: 4.5, height: 4.5)
                            Circle().fill(t.warning.swiftUIColor.opacity(0.85)).frame(width: 4.5, height: 4.5)
                            Circle().fill(t.success.swiftUIColor.opacity(0.85)).frame(width: 4.5, height: 4.5)
                        }
                        .padding(.bottom, 2)
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(t.tabActiveBackground.swiftUIColor)
                            .frame(height: 8)
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(t.accentPrimary.swiftUIColor)
                                    .frame(width: 3, height: 5)
                                    .padding(.leading, 2)
                            }
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(t.tabInactiveBackground.swiftUIColor)
                            .frame(height: 7)
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(t.tabInactiveBackground.swiftUIColor.opacity(0.7))
                            .frame(height: 7)
                        Spacer()
                    }
                    .padding(5)
                    .frame(width: 42)
                    .background(t.sidebarBackground.swiftUIColor)

                    // Mini toolbar + viewport
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(t.urlBarBackground.swiftUIColor)
                            .frame(height: 10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(t.borderSubtle.swiftUIColor, lineWidth: 0.6)
                            )
                        RoundedRectangle(cornerRadius: 4)
                            .fill(t.contentViewportBackground.swiftUIColor)
                            .overlay(alignment: .topLeading) {
                                VStack(alignment: .leading, spacing: 3) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(t.primaryText.swiftUIColor.opacity(0.8))
                                        .frame(width: 42, height: 3.5)
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(t.secondaryText.swiftUIColor.opacity(0.5))
                                        .frame(width: 58, height: 2.5)
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(t.accentPrimary.swiftUIColor.opacity(0.85))
                                        .frame(width: 24, height: 4)
                                        .padding(.top, 2)
                                }
                                .padding(6)
                            }
                    }
                    .padding([.top, .trailing, .bottom], 5)
                }
                .frame(height: 68)
                .background(t.windowBackground.swiftUIColor)
                .clipShape(RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                        .strokeBorder(t.borderSubtle.swiftUIColor, lineWidth: 0.8)
                )

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(theme.manifest.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(t.primaryText.swiftUIColor)
                        Text(t.oledMode ? "OLED Dark" : (t.isDark ? "Dark" : "Light"))
                            .font(.system(size: 10))
                            .foregroundStyle(t.secondaryText.swiftUIColor)
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(t.accentPrimary.swiftUIColor)
                    }
                }
            }
            .padding(LunarDesign.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                    .fill(t.elevatedSurface.swiftUIColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                    .strokeBorder(
                        isSelected ? t.accentPrimary.swiftUIColor : t.borderSubtle.swiftUIColor,
                        lineWidth: isSelected ? 1.8 : 0.8
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
