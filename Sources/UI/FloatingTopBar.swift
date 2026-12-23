import BrowserCore
import SwiftUI

/// Single floating Liquid Glass navigation layer anchored over the top edge of the window.
/// Three tightly scoped 36pt capsules inside ONE `GlassEffectContainer(spacing: 10)`.
/// The address `TextField` stays permanently mounted so clicks always focus immediately.
public struct FloatingTopBar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    @ObservedObject var uiState: LunarUIState
    @FocusState.Binding var isAddressFocused: Bool
    let namespace: Namespace.ID

    public init(
        browserController: BrowserController,
        uiState: LunarUIState,
        isAddressFocused: FocusState<Bool>.Binding,
        namespace: Namespace.ID
    ) {
        self.browserController = browserController
        self.tabManager = browserController.tabManager
        self.uiState = uiState
        self._isAddressFocused = isAddressFocused
        self.namespace = namespace
    }

    private var activeTab: BrowserTab? {
        tabManager.activeTab
    }

    private var isSecure: Bool {
        browserController.omniboxText.lowercased().hasPrefix("https://")
    }

    private var isLoading: Bool {
        activeTab?.isLoading ?? false
    }

    public var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                // Left Capsule: Sidebar toggle, hairline divider, Back, Forward
                HStack(spacing: 2) {
                    ChromeIconButton(
                        systemName: "sidebar.left",
                        isActive: uiState.showSidebar,
                        helpText: "Toggle Sidebar (⌘S)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.showSidebar.toggle()
                        }
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 0.5, height: 14)
                        .padding(.horizontal, 2)

                    ChromeIconButton(
                        systemName: "chevron.left",
                        isDisabled: !browserController.canGoBack,
                        helpText: "Back (⌘[)"
                    ) {
                        browserController.goBack()
                    }

                    ChromeIconButton(
                        systemName: "chevron.right",
                        isDisabled: !browserController.canGoForward,
                        helpText: "Forward (⌘])"
                    ) {
                        browserController.goForward()
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 36)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("lunar-capsule-nav", in: namespace)

                Spacer(minLength: 8)

                // Center Capsule: Permanently mounted address & search TextField
                HStack(spacing: 8) {
                    Image(systemName: isSecure ? "lock.fill" : "globe")
                        .font(.system(size: 12.5, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.primary.opacity(0.62))

                    TextField("Search anything or enter website", text: $browserController.omniboxText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.primary)
                        .focused($isAddressFocused)
                        .onSubmit {
                            let target = browserController.omniboxText
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            isAddressFocused = false
                            guard !target.isEmpty else { return }
                            browserController.navigate(to: target)
                        }

                    if isLoading {
                        ChromeIconButton(
                            systemName: "xmark",
                            helpText: "Stop Loading"
                        ) {
                            browserController.stopLoading()
                        }
                    } else if !browserController.omniboxText.isEmpty {
                        ChromeIconButton(
                            systemName: "arrow.clockwise",
                            helpText: "Reload (⌘R)"
                        ) {
                            browserController.reload()
                        }
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .frame(minWidth: 260, idealWidth: 460, maxWidth: 520)
                .frame(height: 36)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("lunar-capsule-omnibox", in: namespace)
                .overlay(alignment: .bottom) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .scaleEffect(x: 1.0, y: 0.45, anchor: .center)
                            .frame(maxWidth: 440, maxHeight: 2)
                            .offset(y: 4)
                            .transition(.opacity)
                    }
                }

                Spacer(minLength: 8)

                // Separate Downloads circle immediately left of the right capsule
                ChromeIconButton(
                    systemName: "arrow.down",
                    isActive: uiState.showDownloads,
                    helpText: "Downloads (⌘J)"
                ) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showDownloads.toggle()
                        if uiState.showDownloads {
                            uiState.showCommandPalette = false
                            uiState.showSettings = false
                            uiState.showPerformanceCenter = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-downloads", in: namespace)

                // Right Capsule: New Tab, Command Palette, Settings
                HStack(spacing: 2) {
                    ChromeIconButton(
                        systemName: "plus",
                        helpText: "New Tab (⌘T)"
                    ) {
                        _ = browserController.openNewTab()
                        uiState.startSearchQuery = ""
                        uiState.requestAddressFocus()
                    }

                    ChromeIconButton(
                        systemName: "command",
                        isActive: uiState.showCommandPalette,
                        helpText: "Commands & Tabs (⌘K)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.showCommandPalette.toggle()
                            if uiState.showCommandPalette { uiState.showSettings = false }
                        }
                    }

                    ChromeIconButton(
                        systemName: "gearshape",
                        isActive: uiState.showSettings,
                        helpText: "Settings (⌘,)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.showSettings.toggle()
                            if uiState.showSettings { uiState.showCommandPalette = false }
                        }
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 36)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("lunar-capsule-actions", in: namespace)
            }
            .padding(.leading, 80) // Clearance for native macOS traffic lights
            .padding(.trailing, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
    }
}
