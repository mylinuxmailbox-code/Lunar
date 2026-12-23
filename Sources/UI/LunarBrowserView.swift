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
    @Published public var commandQuery: String = ""
    @Published public var startSearchQuery: String = ""
    @Published public var focusAddressToken: Int = 0
    @Published public var lastMemoryMessage: String = ""

    public init() {}

    public func requestAddressFocus() {
        focusAddressToken += 1
    }
}

/// Root macOS 26+ Liquid Glass browser view.
/// Webpage renders 100% edge-to-edge behind ONE floating `GlassEffectContainer` top bar.
/// On `about:newtab`, renders a streamlined SF Pro start screen regardless of chosen search engine.
public struct LunarBrowserView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var uiState: LunarUIState
    @FocusState private var isAddressFocused: Bool
    @FocusState private var isStartSearchFocused: Bool
    @Namespace private var glassNamespace

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.uiState = uiState
    }

    private var isStartPage: Bool {
        guard let urlStr = browserController.tabManager.activeTab?.urlString else { return true }
        return urlStr == "about:newtab" || urlStr == "about:blank" || urlStr.isEmpty
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // 100% edge-to-edge content layer
            Group {
                if isStartPage {
                    startScreen
                } else {
                    WebKitCanvas(webView: browserController.activeWebView)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            // Single floating Liquid Glass top bar (never nested inside another glassEffect)
            FloatingTopBar(
                browserController: browserController,
                uiState: uiState,
                isAddressFocused: $isAddressFocused,
                namespace: glassNamespace
            )
            .ignoresSafeArea(edges: .top)
            .zIndex(10)

            // Floating 230pt Liquid Glass sidebar when toggled
            if uiState.showSidebar {
                HStack {
                    FloatingTabSidebar(
                        browserController: browserController,
                        tabManager: browserController.tabManager,
                        namespace: glassNamespace
                    )
                    .padding(.leading, 12)
                    .padding(.top, 54)
                    .padding(.bottom, 12)
                    Spacer()
                }
                .ignoresSafeArea()
                .transition(.move(edge: .leading).combined(with: .opacity))
                .zIndex(20)
            }

            // Command Palette & Extra Features Menu (⌘K)
            if uiState.showCommandPalette {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture {
                        uiState.showCommandPalette = false
                    }
                    .zIndex(29)

                commandPalette
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(30)
            }

            // Native Liquid Glass Settings Panel (⌘,) — zero AI features
            if uiState.showSettings {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture {
                        uiState.showSettings = false
                    }
                    .zIndex(29)

                LunarSettingsView(browserController: browserController, uiState: uiState)
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    .zIndex(30)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showSidebar)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showCommandPalette)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showSettings)
        .onChange(of: uiState.focusAddressToken) { _, _ in
            isAddressFocused = true
        }
    }

    // MARK: - Streamlined SF Pro Start Screen (works identically for every search engine)

    private var startScreen: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Text("Lunar.")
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
                        .onSubmit {
                            let query = uiState.startSearchQuery
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !query.isEmpty else { return }
                            uiState.startSearchQuery = ""
                            browserController.navigate(to: query)
                        }

                    if !uiState.startSearchQuery.isEmpty {
                        ChromeIconButton(
                            systemName: "arrow.right",
                            helpText: "Search"
                        ) {
                            let query = uiState.startSearchQuery
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !query.isEmpty else { return }
                            uiState.startSearchQuery = ""
                            browserController.navigate(to: query)
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .frame(maxWidth: 500)
                .frame(height: 44)
                .glassEffect(.regular.interactive(), in: .capsule)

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
            .padding(.horizontal, 24)
            .offset(y: -24)
        }
        .onAppear {
            isStartSearchFocused = true
        }
    }

    // MARK: - Command Palette & Extra Features Hub

    private var commandPalette: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.primary.opacity(0.60))
                TextField("Jump to tab, search, or enter URL", text: $uiState.commandQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        let q = uiState.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        uiState.commandQuery = ""
                        uiState.showCommandPalette = false
                        if !q.isEmpty {
                            browserController.navigate(to: q)
                        }
                    }
                ChromeIconButton(systemName: "xmark", helpText: "Close") {
                    uiState.showCommandPalette = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            // Quick Actions
            VStack(alignment: .leading, spacing: 2) {
                Text("Actions")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 2)

                commandRow(icon: "plus", title: "New Tab", shortcut: "⌘T") {
                    _ = browserController.openNewTab()
                    uiState.showCommandPalette = false
                }
                commandRow(icon: "eye.slash", title: "New Disposable Tab", shortcut: "⌘⇧N") {
                    _ = browserController.openNewTab(isDisposable: true)
                    uiState.showCommandPalette = false
                }
                commandRow(icon: "sidebar.left", title: uiState.showSidebar ? "Hide Sidebar" : "Show Sidebar", shortcut: "⌘S") {
                    uiState.showSidebar.toggle()
                    uiState.showCommandPalette = false
                }
                commandRow(icon: "moon.zzz", title: "Hibernate Inactive Tabs", shortcut: "") {
                    let count = browserController.optimizeMemoryNow()
                    uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Memory already optimal"
                }
                commandRow(icon: "gearshape", title: "Settings", shortcut: "⌘,") {
                    uiState.showCommandPalette = false
                    uiState.showSettings = true
                }

                if !uiState.lastMemoryMessage.isEmpty {
                    Text(uiState.lastMemoryMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.55))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                }
            }
            .padding(.horizontal, 6)

            // Search Engine Picker
            HStack(spacing: 4) {
                Text("Engine")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.primary.opacity(0.45))
                Spacer()
                ForEach(SearchEngine.allCases, id: \.self) { engine in
                    let selected = browserController.settings.searchEngine == engine
                    Button {
                        var updated = browserController.settings
                        updated.setSearchEngine(engine)
                        browserController.settings = updated
                    } label: {
                        Text(engine.rawValue.replacingOccurrences(of: " Search", with: ""))
                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            .foregroundStyle(Color.primary.opacity(selected ? 0.92 : 0.55))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Group {
                                    if selected {
                                        Capsule().fill(Color.primary.opacity(0.10))
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)

            // Open Tabs
            VStack(alignment: .leading, spacing: 2) {
                Text("Tabs")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 2)

                ForEach(filteredTabs) { tab in
                    HStack(spacing: 8) {
                        Image(systemName: "globe")
                            .font(.system(size: 12.5, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.60))
                        Text(tab.title.isEmpty ? "New Tab" : tab.title)
                            .font(.system(size: 12.5))
                            .lineLimit(1)
                        Spacer()
                        Text(cleanHost(tab.urlString))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(
                        Group {
                            if tab.id == browserController.tabManager.activeTabID {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.10))
                            }
                        }
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        browserController.selectTab(id: tab.id)
                        uiState.showCommandPalette = false
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .frame(width: 500)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func commandRow(icon: String, title: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.92))
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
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

    private var filteredTabs: [BrowserTab] {
        let q = uiState.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return browserController.tabManager.tabs }
        return browserController.tabManager.tabs.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }
    }

    private func cleanHost(_ raw: String) -> String {
        if raw == "about:newtab" || raw == "about:blank" { return "Start" }
        return URL(string: raw)?.host ?? raw
    }
}
