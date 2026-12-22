import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

public struct VerticalTabSidebarView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    let tokens: LunarThemeTokens
    let isExpanded: Bool
    let isLeftSide: Bool
    let onToggleExpand: () -> Void
    let onSelect: (UUID) -> Void
    let onClose: (UUID) -> Void
    let onDuplicate: (UUID) -> Void
    let onNewTab: () -> Void
    let onNewDisposableTab: () -> Void

    public init(
        browserController: BrowserController,
        tabManager: TabManager,
        tokens: LunarThemeTokens,
        isExpanded: Bool,
        isLeftSide: Bool,
        onToggleExpand: @escaping () -> Void,
        onSelect: @escaping (UUID) -> Void,
        onClose: @escaping (UUID) -> Void,
        onDuplicate: @escaping (UUID) -> Void,
        onNewTab: @escaping () -> Void,
        onNewDisposableTab: @escaping () -> Void
    ) {
        self.browserController = browserController
        self.tabManager = tabManager
        self.tokens = tokens
        self.isExpanded = isExpanded
        self.isLeftSide = isLeftSide
        self.onToggleExpand = onToggleExpand
        self.onSelect = onSelect
        self.onClose = onClose
        self.onDuplicate = onDuplicate
        self.onNewTab = onNewTab
        self.onNewDisposableTab = onNewDisposableTab
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LunarDesign.Spacing.sm) {
            // Top bar with macOS traffic-light clearance when mounted on left
            HStack(spacing: 4) {
                LunarIconButton(
                    systemName: isExpanded ? "sidebar.left" : "sidebar.right",
                    tokens: tokens,
                    helpText: isExpanded ? "Collapse Sidebar" : "Expand Sidebar",
                    action: onToggleExpand
                )

                if isExpanded {
                    Text("Lunar")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                    Spacer()
                    LunarIconButton(
                        systemName: "eye.slash",
                        tokens: tokens,
                        helpText: "New Disposable Tab (Cmd+Shift+N)",
                        action: onNewDisposableTab
                    )
                    LunarIconButton(
                        systemName: "plus",
                        tokens: tokens,
                        helpText: "New Tab (Cmd+T)",
                        action: onNewTab
                    )
                }
            }
            .padding(.horizontal, LunarDesign.Spacing.sm)
            .padding(.top, isLeftSide ? 36 : 10)

            // Workspace switcher
            if isExpanded {
                HStack(spacing: 4) {
                    ForEach(BrowserProfileKind.allCases, id: \.self) { kind in
                        let selected = browserController.workspaceManager.activeKind == kind
                        Button {
                            browserController.switchWorkspace(kind)
                        } label: {
                            HStack(spacing: 4) {
                                if selected {
                                    Circle()
                                        .fill(tokens.accentPrimary.swiftUIColor)
                                        .frame(width: 5, height: 5)
                                }
                                Text(shortName(for: kind))
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? tokens.primaryText.swiftUIColor : tokens.mutedText.swiftUIColor)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                                    .fill(selected ? tokens.tabActiveBackground.swiftUIColor : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.sm + 2, style: .continuous)
                        .fill(tokens.urlBarBackground.swiftUIColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.sm + 2, style: .continuous)
                        .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.7)
                )
                .padding(.horizontal, LunarDesign.Spacing.sm)
            }

            Rectangle()
                .fill(tokens.separator.swiftUIColor)
                .frame(height: 0.8)
                .padding(.horizontal, LunarDesign.Spacing.sm)

            // Tabs list
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(tabManager.tabs) { tab in
                        let isActive = tab.id == tabManager.activeTabID
                        HStack(spacing: LunarDesign.Spacing.sm) {
                            if tab.isLoading {
                                ProgressView().controlSize(.mini)
                            } else if tab.isDisposable {
                                Image(systemName: "eye.slash.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(tokens.warning.swiftUIColor)
                            } else if tab.isSuspended {
                                Image(systemName: "moon.zzz.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(tokens.mutedText.swiftUIColor)
                            } else {
                                Image(systemName: tab.isPinned ? "pin.fill" : "globe")
                                    .font(.system(size: 11))
                                    .foregroundStyle(isActive ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                            }

                            if isExpanded {
                                Text(tab.title)
                                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                                    .foregroundStyle(isActive ? tokens.primaryText.swiftUIColor : tokens.secondaryText.swiftUIColor)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Button(action: { onClose(tab.id) }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                                        .padding(3)
                                }
                                .buttonStyle(.plain)
                                .opacity(isActive ? 0.85 : 0.35)
                            }
                        }
                        .padding(.horizontal, isExpanded ? 10 : 0)
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: isExpanded ? .leading : .center)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.sm + 1, style: .continuous)
                                .fill(isActive ? tokens.tabActiveBackground.swiftUIColor : Color.clear)
                        )
                        .overlay(alignment: .leading) {
                            if isActive && isExpanded {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(tokens.accentPrimary.swiftUIColor)
                                    .frame(width: 2.5, height: 16)
                                    .padding(.leading, 3)
                            }
                        }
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
                }
                .padding(.horizontal, LunarDesign.Spacing.sm)
            }

            Spacer(minLength: 0)

            // Bottom utility bar
            HStack {
                if !isExpanded {
                    LunarIconButton(
                        systemName: "plus",
                        tokens: tokens,
                        helpText: "New Tab (Cmd+T)",
                        action: onNewTab
                    )
                } else {
                    Text("\(tabManager.tabs.count) tab\(tabManager.tabs.count == 1 ? "" : "s")")
                        .font(.system(size: 11))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                    Spacer()
                    Text(browserController.settings.operatingMode.rawValue)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(tokens.urlBarBackground.swiftUIColor)
                        )
                }
            }
            .padding(.horizontal, LunarDesign.Spacing.md)
            .padding(.bottom, LunarDesign.Spacing.sm)
        }
        .frame(width: isExpanded ? LunarDesign.Size.sidebarExpandedWidth : LunarDesign.Size.sidebarCompactWidth)
        .background(tokens.sidebarBackground.swiftUIColor)
    }

    private func shortName(for kind: BrowserProfileKind) -> String {
        switch kind {
        case .default: return "Main"
        case .work: return "Work"
        case .development: return "Dev"
        }
    }
}
