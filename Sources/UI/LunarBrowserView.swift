import BrowserCore
import Shared
import SwiftUI

/// Observable UI state for Lunar's native Liquid Glass browser shell.
/// Avoids `@State` so builds succeed under both Xcode and Swift Command Line Tools.
@MainActor
public final class LunarUIState: ObservableObject {
    @Published public var showSidebar: Bool = false
    @Published public var showCommandPalette: Bool = false
    @Published public var showSettings: Bool = false
    @Published public var showDownloads: Bool = false
    @Published public var showBookmarks: Bool = false
    @Published public var showWebsiteShortcuts: Bool = false
    @Published public var showPerformanceCenter: Bool = false
    @Published public var showOnboarding: Bool = false
    @Published public var isFocusMode: Bool = false
    @Published public var settingsTab: LunarSettingsTab = .general

    @Published public var commandQuery: String = ""
    @Published public var startSearchQuery: String = ""
    @Published public var focusAddressToken: Int = 0
    @Published public var lastMemoryMessage: String = ""
    @Published public var privacyStatusMessage: String = ""
    @Published public var profileNameDraft: String = ""
    @Published public var profileEmailDraft: String = ""
    @Published public var newProfileNameDraft: String = ""
    @Published public var showNewProfileField: Bool = false
    @Published public var historyFilterQuery: String = ""
    @Published public var bookmarkFilterQuery: String = ""
    @Published public var newBookmarkListName: String = ""
    @Published public var selectedBookmarkListID: UUID?
    @Published public var selectedSuggestionIndex: Int = -1
    @Published public var shortcutTitleDraft: String = ""
    @Published public var shortcutURLDraft: String = ""
    @Published public var shortcutKeyDraft: String = ""
    @Published public var stealthPhrase: String = "Stealth time?"
    @Published public var latestMemoryMB: Double?
    @Published public var latestCPUSeconds: Double?
    public let sidebarWorkspaceState = SidebarWorkspaceUIState()
    public let onboardingState = LunarOnboardingState()

    public init() {}

    public func requestAddressFocus() {
        focusAddressToken += 1
    }

    /// On-demand sampling only — zero background timers when Performance Center is closed.
    public func samplePerformanceNow() {
        latestMemoryMB = PerformanceMetricsStore.queryPhysicalFootprintMB()
        latestCPUSeconds = PerformanceMetricsStore.queryCPUTimeSeconds()
    }
}

/// Root macOS 26+ Liquid Glass browser view (zero AI features).
/// Webpage renders 100% edge-to-edge behind ONE floating `GlassEffectContainer` top bar.
public struct LunarBrowserView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    @ObservedObject var uiState: LunarUIState
    @FocusState private var isAddressFocused: Bool
    @FocusState private var isStartSearchFocused: Bool
    @Namespace private var glassNamespace

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.tabManager = browserController.tabManager
        self.uiState = uiState
    }

    private var activeTab: BrowserTab? {
        tabManager.activeTab
    }

    private var isStartPage: Bool {
        guard let urlStr = activeTab?.urlString else { return true }
        return urlStr == "about:newtab" || urlStr == "about:blank" || urlStr.isEmpty
    }

    private var isStealthActive: Bool {
        activeTab?.isDisposable == true
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Dedicated top chrome zone so the top bar never overlaps webpage content.
                if !uiState.isFocusMode {
                    FloatingTopBar(
                        browserController: browserController,
                        uiState: uiState,
                        isAddressFocused: $isAddressFocused,
                        namespace: glassNamespace
                    )
                    .frame(height: 52)
                    .transition(.move(edge: .top).combined(with: .opacity))

                    if browserController.settings.tabLayout == .horizontal && !browserController.settings.operatingMode.isLiteUI {
                        HorizontalTabBar(
                            browserController: browserController,
                            uiState: uiState
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }

                // Side-by-side layout: opening the sidebar compresses the webpage cleanly.
                HStack(spacing: 0) {
                    if uiState.showSidebar && !uiState.isFocusMode && !browserController.settings.operatingMode.isLiteUI {
                        FloatingTabSidebar(
                            browserController: browserController,
                            tabManager: browserController.tabManager,
                            uiState: uiState.sidebarWorkspaceState,
                            namespace: glassNamespace
                        )
                        .padding(.leading, 10)
                        .padding(.trailing, 8)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    }

                    ZStack {
                        // Keep WebKitCanvas permanently mounted so its compositor surface is always live & sized.
                        WebKitCanvas(webView: browserController.activeWebView)
                            .opacity(isStartPage || browserController.lastNavigationError != nil ? 0 : 1)
                            .allowsHitTesting(!isStartPage && browserController.lastNavigationError == nil)

                        if isStartPage {
                            startScreen
                        } else if let errorMsg = browserController.lastNavigationError {
                            VStack(spacing: 12) {
                                Image(systemName: "wifi.exclamationmark")
                                    .font(.system(size: 28, weight: .medium))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(Color.primary.opacity(0.60))
                                Text("Could not load page")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(errorMsg)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color.primary.opacity(0.55))
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: 420)
                                Button("Retry") {
                                    browserController.reload()
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.primary.opacity(0.10)))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(nsColor: .windowBackgroundColor))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .ignoresSafeArea(edges: uiState.isFocusMode ? .all : .top)

            if uiState.showCommandPalette {
                dismissBackdrop { uiState.showCommandPalette = false }
                commandPalette
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(30)
            }

            if uiState.showSettings {
                dismissBackdrop { uiState.showSettings = false }
                LunarSettingsView(browserController: browserController, uiState: uiState)
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(30)
            }

            if isAddressFocused {
                let suggestions = browserController.profileManager.addressSuggestions(for: browserController.omniboxText)
                if !suggestions.isEmpty {
                    AddressSuggestionsDropdown(
                        suggestions: suggestions,
                        selectedIndex: uiState.selectedSuggestionIndex
                    ) { entry in
                        isAddressFocused = false
                        uiState.selectedSuggestionIndex = -1
                        browserController.navigate(to: entry.urlString)
                    }
                    .padding(.top, 52)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(28)
                }
            }

            if uiState.showWebsiteShortcuts {
                dismissBackdrop { uiState.showWebsiteShortcuts = false }
                WebsiteShortcutsPopover(
                    browserController: browserController,
                    profileManager: browserController.profileManager,
                    uiState: uiState
                )
                .padding(.top, 54)
                .padding(.trailing, 180)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .ignoresSafeArea(edges: .top)
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .topTrailing)))
                .zIndex(30)
            }

            if uiState.showBookmarks {
                dismissBackdrop { uiState.showBookmarks = false }
                LunarBookmarksPopover(
                    browserController: browserController,
                    profileManager: browserController.profileManager,
                    uiState: uiState
                )
                .padding(.top, 54)
                .padding(.leading, 186)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ignoresSafeArea(edges: .top)
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading)))
                .zIndex(30)
            }

            if uiState.showDownloads {
                dismissBackdrop { uiState.showDownloads = false }
                DownloadsPanelView(
                    downloadManager: browserController.downloadManager,
                    uiState: uiState
                ) { url in
                    browserController.setDownloadDirectory(url)
                }
                .padding(.top, 54)
                .ignoresSafeArea(edges: .top)
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                .zIndex(30)
            }

            if uiState.showPerformanceCenter {
                dismissBackdrop { uiState.showPerformanceCenter = false }
                performanceCenterPanel
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(30)
            }

            // Subtle Exit Focus Mode pill so users can never get trapped when chrome is hidden.
            if uiState.isFocusMode {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                uiState.isFocusMode = false
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.right.and.arrow.up.left")
                                    .font(.system(size: 11, weight: .medium))
                                Text("Exit Focus")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .opacity(0.55)
                        .padding(.top, 10)
                        .padding(.trailing, 14)
                        .help("Exit Focus Mode (Cmd + Shift + F or Esc)")
                    }
                    Spacer()
                }
                .ignoresSafeArea(edges: .top)
                .zIndex(25)
                .transition(.opacity)
            }

            // Floating Stealth Mode button anchored bottom-right (hidden in Focus, Lite, and Lite Pro Modes)
            if !uiState.isFocusMode && !browserController.settings.operatingMode.isLiteUI {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ChromeIconButton(
                            systemName: isStealthActive ? "eye" : "eye.slash",
                            isActive: isStealthActive,
                            helpText: isStealthActive ? "Exit Stealth Mode" : "Enter Stealth Mode (Cmd + Shift + N)"
                        ) {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                if isStealthActive {
                                    // Exit Stealth Mode: close current Stealth tab and return to a normal tab.
                                    if let stealthID = tabManager.activeTabID {
                                        browserController.closeTab(id: stealthID)
                                    }
                                    if let normalTab = tabManager.tabs.first(where: { !$0.isDisposable }) {
                                        browserController.selectTab(id: normalTab.id)
                                    } else {
                                        _ = browserController.openNewTab(urlString: "about:newtab", isDisposable: false)
                                    }
                                    uiState.startSearchQuery = ""
                                } else {
                                    // Enter Stealth Mode: open isolated non-persistent tab.
                                    _ = browserController.openNewTab(isDisposable: true)
                                    uiState.stealthPhrase = browserController.randomStealthPhrase()
                                    uiState.startSearchQuery = ""
                                }
                            }
                        }
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .glassEffectID("lunar-circle-stealth", in: glassNamespace)
                        .padding(.trailing, 14)
                        .padding(.bottom, 14)
                    }
                }
                .zIndex(15)
            }
            if uiState.showOnboarding {
                LunarOnboardingView(browserController: browserController, state: uiState.onboardingState) {
                    browserController.ensureInitialTabIfNeeded()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showOnboarding = false
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity)
                .zIndex(50)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showSidebar)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showOnboarding)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showCommandPalette)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showSettings)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showBookmarks)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showWebsiteShortcuts)
        .background(
            WebsiteShortcutKeyMonitorView(
                onTrigger: { key in
                    if let shortcut = browserController.profileManager.websiteShortcut(forKey: key) {
                        _ = browserController.openNewTab(urlString: shortcut.urlString, isDisposable: false)
                        return true
                    }
                    return false
                },
                onToggleFocusMode: {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.isFocusMode.toggle()
                    }
                },
                onEscape: {
                    if uiState.isFocusMode
                        && !uiState.showSettings
                        && !uiState.showCommandPalette
                        && !uiState.showBookmarks
                        && !uiState.showDownloads
                        && !uiState.showWebsiteShortcuts
                        && !isAddressFocused {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.isFocusMode = false
                        }
                        return true
                    }
                    return false
                }
            )
        )
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showDownloads)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showPerformanceCenter)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.isFocusMode)
        .onChange(of: uiState.focusAddressToken) { _, _ in
            isAddressFocused = true
        }
        .preferredColorScheme(preferredScheme)
    }

    private var preferredScheme: ColorScheme? {
        switch browserController.settings.appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private func dismissBackdrop(_ action: @escaping () -> Void) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .onTapGesture(perform: action)
            .zIndex(29)
    }

    // MARK: - Streamlined SF Pro Start Screen ("Lunar." or random Stealth phrase)

    private var startScreen: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                if isStealthActive {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 12, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                        Text("Stealth Mode")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Color.primary.opacity(0.55))
                }

                Text(isStealthActive ? uiState.stealthPhrase : "Lunar.")
                    .font(.system(size: 56, weight: .semibold))
                    .tracking(-1.2)
                    .foregroundStyle(Color.primary)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.primary.opacity(0.50))

                    TextField("Search anything", text: $uiState.startSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.primary)
                        .focused($isStartSearchFocused)
                        .onSubmit { submitStartSearch() }

                    if !uiState.startSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ChromeIconButton(systemName: "arrow.right", helpText: "Search") {
                            submitStartSearch()
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .frame(maxWidth: 500)
                .frame(height: 44)
                .glassEffect(.regular.interactive(), in: .capsule)

                if isStealthActive {
                    Text("No persistent cookies or history. Does not make you anonymous to websites or your network.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.45))
                        .multilineTextAlignment(.center)
                } else {
                    Menu {
                        ForEach(SearchEngine.allCases, id: \.self) { engine in
                            Button(browserController.settings.searchEngine == engine ? "✓ \(engine.rawValue)" : engine.rawValue) {
                                var updated = browserController.settings
                                updated.setSearchEngine(engine)
                                browserController.settings = updated
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(browserController.settings.searchEngine.rawValue)
                                .font(.system(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.48))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.40))
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 24)
            .offset(y: -24)
        }
        .onAppear {
            if isStealthActive {
                uiState.stealthPhrase = browserController.randomStealthPhrase()
            }
            isStartSearchFocused = true
        }
    }

    private func submitStartSearch() {
        let query = uiState.startSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        uiState.startSearchQuery = ""
        isStartSearchFocused = false
        browserController.navigate(to: query)
    }

    // MARK: - Quick Actions Command Palette (⌘K)

    private var commandPalette: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.primary.opacity(0.60))
                TextField("Jump to tab, action, or enter URL", text: $uiState.commandQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        let q = uiState.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        uiState.commandQuery = ""
                        uiState.showCommandPalette = false
                        if !q.isEmpty { browserController.navigate(to: q) }
                    }
                ChromeIconButton(systemName: "xmark", helpText: "Close") {
                    uiState.showCommandPalette = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            VStack(alignment: .leading, spacing: 2) {
                Text("Quick Actions")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .padding(.horizontal, 12)

                ForEach(browserController.quickActionsStore.filtered(query: uiState.commandQuery)) { item in
                    Button {
                        runQuickAction(item.id)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.iconName)
                                .font(.system(size: 12.5, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(0.75))
                                .frame(width: 18)
                            Text(item.title)
                                .font(.system(size: 12.5))
                            Spacer()
                            if !item.shortcut.isEmpty {
                                Text(item.shortcut)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.primary.opacity(0.42))
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 10)
        }
        .frame(width: 480)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func runQuickAction(_ id: String) {
        uiState.showCommandPalette = false
        switch id {
        case "new-tab":
            _ = browserController.openNewTab()
        case "new-stealth-tab":
            _ = browserController.openNewTab(isDisposable: true)
            uiState.stealthPhrase = browserController.randomStealthPhrase()
        case "close-tab":
            if let tabID = browserController.tabManager.activeTabID {
                browserController.closeTab(id: tabID)
            }
        case "toggle-sidebar":
            uiState.showSidebar.toggle()
        case "toggle-focus":
            uiState.isFocusMode.toggle()
        case "open-downloads":
            uiState.showDownloads = true
        case "open-privacy":
            uiState.settingsTab = .privacy
            uiState.showSettings = true
        case "open-performance":
            uiState.samplePerformanceNow()
            uiState.showPerformanceCenter = true
        case "hibernate-tabs":
            let count = browserController.optimizeMemoryNow()
            uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Already optimal"
        case "open-settings":
            uiState.showSettings = true
        default:
            break
        }
    }

    // MARK: - Optional Performance Center (on-demand sampling only)

    private var performanceCenterPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Performance Center")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("Sample") { uiState.samplePerformanceNow() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.10)))
                ChromeIconButton(systemName: "xmark", helpText: "Close") {
                    uiState.showPerformanceCenter = false
                }
            }
            perfRow("Process Memory", uiState.latestMemoryMB.map { String(format: "%.1f MB", $0) } ?? "—")
            perfRow("Process CPU Time", uiState.latestCPUSeconds.map { String(format: "%.2f s", $0) } ?? "—")
            perfRow("Active / Sleeping Tabs", "\(browserController.residentWebViewCount) / \(browserController.tabManager.hibernatedCount)")
            perfRow("Low Power Mode", ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")
            perfRow("Per-tab GPU / CPU", "Unavailable via public API")
            HStack {
                Button("Hibernate Inactive") {
                    let count = browserController.optimizeMemoryNow()
                    uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Already optimal"
                    uiState.samplePerformanceNow()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.primary.opacity(0.10)))
                Spacer()
                if !uiState.lastMemoryMessage.isEmpty {
                    Text(uiState.lastMemoryMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.55))
                }
            }
        }
        .padding(16)
        .frame(width: 400)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear { uiState.samplePerformanceNow() }
    }

    private func perfRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(Color.primary.opacity(0.60))
            Spacer()
            Text(value).font(.system(size: 12, weight: .medium).monospacedDigit())
        }
    }
}
