import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

public struct NavigationToolbarView: View {
    @ObservedObject var browserController: BrowserController
    @Binding var showAgentSidebar: Bool
    @Binding var showPerformanceHUD: Bool
    @Binding var showThemeSwitcher: Bool
    let tokens: LunarThemeTokens
    let needsTrafficLightInset: Bool

    public init(
        browserController: BrowserController,
        showAgentSidebar: Binding<Bool>,
        showPerformanceHUD: Binding<Bool>,
        showThemeSwitcher: Binding<Bool>,
        tokens: LunarThemeTokens,
        needsTrafficLightInset: Bool = false
    ) {
        self.browserController = browserController
        self._showAgentSidebar = showAgentSidebar
        self._showPerformanceHUD = showPerformanceHUD
        self._showThemeSwitcher = showThemeSwitcher
        self.tokens = tokens
        self.needsTrafficLightInset = needsTrafficLightInset
    }

    public var body: some View {
        HStack(spacing: LunarDesign.Spacing.xs) {
            if needsTrafficLightInset {
                Spacer().frame(width: 68)
            }

            HStack(spacing: 2) {
                LunarIconButton(
                    systemName: "chevron.left",
                    tokens: tokens,
                    isDisabled: !browserController.canGoBack,
                    helpText: "Back (Cmd+[)",
                    action: { browserController.goBack() }
                )
                LunarIconButton(
                    systemName: "chevron.right",
                    tokens: tokens,
                    isDisabled: !browserController.canGoForward,
                    helpText: "Forward (Cmd+])",
                    action: { browserController.goForward() }
                )
                LunarIconButton(
                    systemName: "arrow.clockwise",
                    tokens: tokens,
                    helpText: "Reload (Cmd+R)",
                    action: { browserController.reload() }
                )
            }

            OmniboxView(text: $browserController.omniboxText, tokens: tokens) { input in
                browserController.navigate(to: input)
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)

            HStack(spacing: 3) {
                Menu {
                    ForEach(BrowserProfileKind.allCases) { kind in
                        Button(browserController.workspaceManager.activeKind == kind ? "✓ \(kind.rawValue)" : kind.rawValue) {
                            browserController.switchWorkspace(kind)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(tokens.accentPrimary.swiftUIColor)
                            .frame(width: 6, height: 6)
                        Text(browserController.workspaceManager.activeKind.rawValue)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                            .fill(tokens.hoverFill.swiftUIColor)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                LunarIconButton(
                    systemName: "paintpalette",
                    tokens: tokens,
                    isActive: showThemeSwitcher,
                    helpText: "Themes & Appearance"
                ) {
                    showThemeSwitcher.toggle()
                    if showThemeSwitcher { showPerformanceHUD = false }
                }

                LunarIconButton(
                    systemName: "speedometer",
                    tokens: tokens,
                    isActive: showPerformanceHUD,
                    helpText: "Resource Intelligence (Cmd+Shift+P)"
                ) {
                    showPerformanceHUD.toggle()
                    if showPerformanceHUD { showThemeSwitcher = false }
                }

                LunarIconButton(
                    systemName: "sparkles",
                    tokens: tokens,
                    isActive: showAgentSidebar,
                    helpText: "AI Assistant (Cmd+Shift+A)"
                ) {
                    showAgentSidebar.toggle()
                }
            }
        }
        .padding(.horizontal, LunarDesign.Spacing.md)
        .frame(height: LunarDesign.Size.toolbarHeight)
        .background(tokens.toolbarBackground.swiftUIColor)
    }
}
