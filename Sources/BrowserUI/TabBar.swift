import BrowserCore
import SwiftUI
import ThemeEngine

public struct TabBarView: View {
    @ObservedObject var tabManager: TabManager
    let tokens: LunarThemeTokens
    let onSelect: (UUID) -> Void
    let onClose: (UUID) -> Void
    let onDuplicate: (UUID) -> Void
    let onNewTab: () -> Void

    public init(
        tabManager: TabManager,
        tokens: LunarThemeTokens,
        onSelect: @escaping (UUID) -> Void,
        onClose: @escaping (UUID) -> Void,
        onDuplicate: @escaping (UUID) -> Void,
        onNewTab: @escaping () -> Void
    ) {
        self.tabManager = tabManager
        self.tokens = tokens
        self.onSelect = onSelect
        self.onClose = onClose
        self.onDuplicate = onDuplicate
        self.onNewTab = onNewTab
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LunarDesign.Spacing.xxs) {
                ForEach(tabManager.tabs) { tab in
                    let isActive = (tab.id == tabManager.activeTabID)
                    HStack(spacing: 6) {
                        if tab.isLoading {
                            ProgressView().controlSize(.mini)
                        } else if tab.isDisposable {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(tokens.warning.swiftUIColor)
                        } else if tab.isSuspended {
                            Image(systemName: "moon.zzz.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(tokens.mutedText.swiftUIColor)
                        } else {
                            Image(systemName: tab.isPinned ? "pin.fill" : "globe")
                                .font(.system(size: 10))
                                .foregroundStyle(isActive ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                        }

                        Text(tab.title)
                            .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                            .foregroundStyle(isActive ? tokens.primaryText.swiftUIColor : tokens.secondaryText.swiftUIColor)
                            .lineLimit(1)
                            .frame(maxWidth: 170, alignment: .leading)

                        Button(action: { onClose(tab.id) }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(tokens.mutedText.swiftUIColor)
                                .padding(3)
                        }
                        .buttonStyle(.plain)
                        .opacity(isActive ? 0.85 : 0.45)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                            .fill(isActive ? tokens.tabActiveBackground.swiftUIColor : tokens.tabInactiveBackground.swiftUIColor.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                            .strokeBorder(isActive ? tokens.borderStrong.swiftUIColor : tokens.borderSubtle.swiftUIColor.opacity(0.6), lineWidth: 0.8)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(tab.id) }
                    .contextMenu {
                        Button("Duplicate Tab") { onDuplicate(tab.id) }
                        Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") {
                            tabManager.setSafeguard(id: tab.id, isPinned: !tab.isPinned)
                        }
                        Divider()
                        Button("Close Tab") { onClose(tab.id) }
                    }
                }

                LunarIconButton(
                    systemName: "plus",
                    tokens: tokens,
                    helpText: "New Tab (Cmd+T)",
                    action: onNewTab
                )
            }
            .padding(.horizontal, LunarDesign.Spacing.md)
        }
        .frame(height: LunarDesign.Size.tabBarHeight)
        .background(tokens.sidebarBackground.swiftUIColor)
    }
}
