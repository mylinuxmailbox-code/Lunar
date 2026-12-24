import BrowserCore
import Shared
import SwiftUI

/// Single floating Liquid Glass navigation layer anchored over the top edge of the window.
/// Three tightly scoped 36pt capsules inside ONE `GlassEffectContainer(spacing: 10)`.
/// The address `TextField` stays permanently mounted so clicks always focus immediately.
public struct FloatingTopBar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    @ObservedObject var profileManager: LunarProfileManager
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
        self.profileManager = browserController.profileManager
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

    private var mode: OperatingMode {
        browserController.settings.operatingMode
    }

    public var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                if mode == .lite {
                    // Lite mode: ONLY Back, Forward, Reload + Search (+ Settings icon to switch back)
                    HStack(spacing: 2) {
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
                        ChromeIconButton(
                            systemName: isLoading ? "xmark" : "arrow.clockwise",
                            helpText: isLoading ? "Stop Loading" : "Reload (⌘R)"
                        ) {
                            if isLoading { browserController.stopLoading() } else { browserController.reload() }
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 36)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("lunar-capsule-nav", in: namespace)

                    Spacer(minLength: 8)
                    omniboxCapsule(showReloadButton: false)
                    Spacer(minLength: 8)

                    liteSettingsCircle
                } else if mode == .litePro {
                    // Lite Pro mode: ONLY Search & Reload (+ minimal Settings icon to switch back)
                    Spacer(minLength: 8)
                    omniboxCapsule(showReloadButton: true)
                    Spacer(minLength: 8)

                    liteSettingsCircle
                } else {
                // Full Lunar UI (Performance / Balanced / Eco)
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

                // Separate Bookmarks circle immediately right of Back/Forward capsule
                ChromeIconButton(
                    systemName: "bookmark",
                    isActive: uiState.showBookmarks,
                    helpText: "Bookmark Lists"
                ) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showBookmarks.toggle()
                        if uiState.showBookmarks {
                            uiState.showCommandPalette = false
                            uiState.showSettings = false
                            uiState.showDownloads = false
                            uiState.showPerformanceCenter = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-bookmarks", in: namespace)

                // Separate Star circle immediately right of Bookmarks circle
                let activeURL = browserController.omniboxText
                let isWebURL = activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://")
                let starred = isWebURL && profileManager.isStarred(activeURL)
                ChromeIconButton(
                    systemName: starred ? "star.fill" : "star",
                    isActive: starred,
                    helpText: isWebURL
                        ? (starred ? "Remove Star" : "Star This Site")
                        : "Open Starred Websites"
                ) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        if isWebURL {
                            _ = profileManager.toggleStar(urlString: activeURL, title: activeTab?.title)
                        } else {
                            uiState.settingsTab = .starred
                            uiState.showSettings = true
                            uiState.showBookmarks = false
                            uiState.showCommandPalette = false
                            uiState.showDownloads = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-star", in: namespace)
                .contextMenu {
                    Button("Open Starred Websites") {
                        uiState.settingsTab = .starred
                        uiState.showSettings = true
                        uiState.showBookmarks = false
                    }
                }

                // Separate Extensions circle immediately left of the address bar (Safari / WebExtensions)
                ChromeIconButton(
                    systemName: "puzzlepiece.extension",
                    isActive: uiState.showSettings && uiState.settingsTab == .extensions,
                    helpText: "Lunar Extensions (Safari / WebExtensions)"
                ) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        if uiState.showSettings && uiState.settingsTab == .extensions {
                            uiState.showSettings = false
                        } else {
                            uiState.settingsTab = .extensions
                            uiState.showSettings = true
                            uiState.showBookmarks = false
                            uiState.showCommandPalette = false
                            uiState.showDownloads = false
                            uiState.showWebsiteShortcuts = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-extensions", in: namespace)

                Spacer(minLength: 8)

                omniboxCapsule(showReloadButton: true)

                Spacer(minLength: 8)

                // Separate Website Shortcuts circle left of Downloads
                ChromeIconButton(
                    systemName: "keyboard",
                    isActive: uiState.showWebsiteShortcuts,
                    helpText: "Website Shortcuts (Option + Cmd + Key)"
                ) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showWebsiteShortcuts.toggle()
                        if uiState.showWebsiteShortcuts {
                            uiState.showBookmarks = false
                            uiState.showCommandPalette = false
                            uiState.showSettings = false
                            uiState.showDownloads = false
                            uiState.showPerformanceCenter = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-shortcuts", in: namespace)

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
                            uiState.showBookmarks = false
                            uiState.showSettings = false
                            uiState.showPerformanceCenter = false
                        }
                    }
                }
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("lunar-circle-downloads", in: namespace)

                // Right Capsule: New Tab, Command Palette, Profile, Settings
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
                        systemName: "person.crop.circle",
                        isActive: uiState.showSettings && uiState.settingsTab == .profile,
                        helpText: "Lunar Profile & Accounts"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            if uiState.showSettings && uiState.settingsTab == .profile {
                                uiState.showSettings = false
                            } else {
                                uiState.settingsTab = .profile
                                uiState.showSettings = true
                                uiState.showCommandPalette = false
                                uiState.showDownloads = false
                            }
                        }
                    }

                    ChromeIconButton(
                        systemName: "gearshape",
                        isActive: uiState.showSettings && uiState.settingsTab != .profile,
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
            }
            .padding(.leading, 80) // Clearance for native macOS traffic lights
            .padding(.trailing, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
    }

    private var liteSettingsCircle: some View {
        ChromeIconButton(
            systemName: "gearshape",
            isActive: uiState.showSettings,
            helpText: "Settings / Switch Mode (⌘,)"
        ) {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                uiState.settingsTab = .modes
                uiState.showSettings.toggle()
            }
        }
        .frame(width: 36, height: 36)
        .glassEffect(.regular.interactive(), in: .circle)
        .glassEffectID("lunar-circle-lite-settings", in: namespace)
    }

    private func omniboxCapsule(showReloadButton: Bool) -> some View {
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
                .onChange(of: isAddressFocused) { _, focused in
                    if focused {
                        uiState.selectedSuggestionIndex = -1
                        DispatchQueue.main.async {
                            NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                        }
                    } else {
                        uiState.selectedSuggestionIndex = -1
                    }
                }
                .onChange(of: browserController.omniboxText) { _, _ in
                    uiState.selectedSuggestionIndex = -1
                }
                .onKeyPress(.downArrow) {
                    let count = profileManager.addressSuggestions(for: browserController.omniboxText).count
                    guard isAddressFocused, count > 0 else { return .ignored }
                    uiState.selectedSuggestionIndex = (uiState.selectedSuggestionIndex + 1) % count
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    let count = profileManager.addressSuggestions(for: browserController.omniboxText).count
                    guard isAddressFocused, count > 0 else { return .ignored }
                    uiState.selectedSuggestionIndex = uiState.selectedSuggestionIndex <= 0
                        ? count - 1
                        : uiState.selectedSuggestionIndex - 1
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard isAddressFocused else { return .ignored }
                    isAddressFocused = false
                    uiState.selectedSuggestionIndex = -1
                    return .handled
                }
                .onSubmit {
                    let suggestions = profileManager.addressSuggestions(for: browserController.omniboxText)
                    let chosen: String
                    if uiState.selectedSuggestionIndex >= 0,
                       uiState.selectedSuggestionIndex < suggestions.count {
                        chosen = suggestions[uiState.selectedSuggestionIndex].urlString
                    } else {
                        chosen = browserController.omniboxText
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    uiState.selectedSuggestionIndex = -1
                    isAddressFocused = false
                    guard !chosen.isEmpty else { return }
                    browserController.navigate(to: chosen)
                }

            if showReloadButton {
                if isLoading {
                    ChromeIconButton(
                        systemName: "xmark",
                        helpText: "Stop Loading"
                    ) {
                        browserController.stopLoading()
                    }
                } else if !browserController.omniboxText.isEmpty || mode == .litePro {
                    ChromeIconButton(
                        systemName: "arrow.clockwise",
                        helpText: "Reload (⌘R)"
                    ) {
                        browserController.reload()
                    }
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
    }
}
