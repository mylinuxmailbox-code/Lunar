import BrowserCore
import SwiftUI

/// Sleek, non-overlapping Liquid Glass horizontal tab strip rendered directly beneath `FloatingTopBar`
/// when `tabLayout == .horizontal`. Pure `SF Pro`, monochrome SF Symbols, zero glass-on-glass.
public struct HorizontalTabBar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    @ObservedObject var uiState: LunarUIState

    public init(
        browserController: BrowserController,
        uiState: LunarUIState
    ) {
        self.browserController = browserController
        self.tabManager = browserController.tabManager
        self.uiState = uiState
    }

    private var workspaceTabs: [BrowserTab] {
        let activeKind = browserController.workspaceManager.activeKind
        return tabManager.tabs.filter { $0.workspace == activeKind }
    }

    public var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(workspaceTabs) { tab in
                        let isActive = tab.id == tabManager.activeTabID
                        HStack(spacing: 6) {
                            Image(systemName: tab.isDisposable ? "eye" : (tab.isLoading ? "arrow.trianglehead.2.clockwise" : "globe"))
                                .font(.system(size: 11, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(isActive ? 0.88 : 0.50))

                            Text(tab.title.isEmpty ? "New Tab" : tab.title)
                                .font(.system(size: 12, weight: isActive ? .medium : .regular))
                                .foregroundStyle(Color.primary.opacity(isActive ? 0.94 : 0.62))
                                .lineLimit(1)
                                .frame(maxWidth: 160, alignment: .leading)

                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    browserController.closeTab(id: tab.id)
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(Color.primary.opacity(isActive ? 0.58 : 0.35))
                                    .frame(width: 16, height: 16)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Close Tab (⌘W)")
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 6)
                        .frame(height: 28)
                        .background(
                            Capsule()
                                .fill(Color.primary.opacity(isActive ? 0.11 : 0.04))
                        )
                        .contentShape(Capsule())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                browserController.selectTab(id: tab.id)
                            }
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                }
                .padding(.horizontal, 10)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: workspaceTabs.map(\.id))

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    _ = browserController.openNewTab()
                    uiState.startSearchQuery = ""
                    uiState.requestAddressFocus()
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
            .help("New Tab (⌘T)")
        }
        .frame(height: 36)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
