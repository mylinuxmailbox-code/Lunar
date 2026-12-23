import AppKit
import BrowserEngineAdapter
import Foundation
import NetworkEngine
import PrivacyEngine
import Shared
import ThemeEngine
import WebKit

/// Central browser controller owning tabs, workspaces, engine adapters, privacy/network engines,
/// content blocker, theme overrides, and WebViews.
@MainActor
public final class BrowserController: NSObject, ObservableObject {
    @Published public var omniboxText: String = ""
    @Published public var canGoBack: Bool = false
    @Published public var canGoForward: Bool = false
    @Published public var settings: AppSettings {
        didSet {
            SettingsStore.save(settings)
            networkEngine.prefetchEnabled = settings.prefetchEnabled
            networkEngine.lowBandwidthMode = settings.lowBandwidthMode
            Task { await lifecycleManager.snapshotCache.setMaxEntries(settings.maxSnapshotCacheEntries) }
        }
    }

    public let workspaceManager: WorkspaceManager
    public let tabManager: TabManager
    public let contentBlocker: ContentBlocker
    public let lifecycleManager: TabLifecycleManager
    public let themeManager: ThemeManager
    public let privacyEngine: PrivacyEngine
    public let networkEngine: NetworkEngine
    public let timingRecorder: NavigationTimingRecorder

    /// Counts explicit `load(_:)` calls dispatched to adapters (used for regression verification).
    public private(set) var navigationRequestCount: Int = 0

    private var adapters: [UUID: WebKitEngineAdapter] = [:]
    private var observations: [UUID: [NSKeyValueObservation]] = [:]

    public init(
        workspaceManager: WorkspaceManager = WorkspaceManager(),
        tabManager: TabManager = TabManager(),
        themeManager: ThemeManager? = nil,
        privacyEngine: PrivacyEngine = PrivacyEngine(),
        networkEngine: NetworkEngine? = nil,
        settings: AppSettings = SettingsStore.load(),
        deferInitialTab: Bool = false,
        timingRecorder: NavigationTimingRecorder = NavigationTimingRecorder()
    ) {
        self.workspaceManager = workspaceManager
        self.tabManager = tabManager
        self.contentBlocker = ContentBlocker()
        self.lifecycleManager = TabLifecycleManager(maxSnapshotEntries: settings.maxSnapshotCacheEntries)
        self.themeManager = themeManager ?? ThemeManager(initialThemeID: settings.activeThemeID)
        self.privacyEngine = privacyEngine
        self.networkEngine = networkEngine ?? NetworkEngine(
            prefetchEnabled: settings.prefetchEnabled,
            lowBandwidthMode: settings.lowBandwidthMode
        )
        self.timingRecorder = timingRecorder
        self.settings = settings
        super.init()

        // Warm persistent content rule list immediately on launch (lookup before compile).
        contentBlocker.preload()

        lifecycleManager.onMemoryPressureTrim = { [weak self] in
            self?.suspendExcessInactiveTabs()
        }

        if !deferInitialTab && settings.hasCompletedOnboarding && tabManager.tabs.isEmpty {
            _ = openNewTab(urlString: "about:newtab")
        }
    }

    public var resolvedTheme: InstalledTheme {
        themeManager.resolveTheme(for: settings.appearanceMode)
    }

    public var activeTokens: LunarThemeTokens {
        LunarThemeTokens.derive(from: resolvedTheme.manifest)
    }

    public func ensureInitialTabIfNeeded() {
        if tabManager.tabs.isEmpty {
            _ = openNewTab(urlString: "about:newtab")
        }
    }

    public func selectTheme(id: String) {
        themeManager.selectTheme(id: id)
        var updated = settings
        updated.activeThemeID = themeManager.activeThemeID
        settings = updated
        applyThemeToAllTabs()
    }

    public func setAppearanceMode(_ mode: AppearanceMode) {
        var updated = settings
        updated.appearanceMode = mode
        settings = updated
        applyThemeToAllTabs()
    }

    /// Pure read-only lookup — never allocates or triggers loads during SwiftUI body evaluation.
    public var activeAdapter: (any BrowserEngineAdapter)? {
        guard let id = tabManager.activeTabID else { return nil }
        return adapters[id]
    }

    /// Pure read-only lookup — never allocates or triggers loads during SwiftUI body evaluation.
    public var activeWebView: WKWebView? {
        guard let id = tabManager.activeTabID else { return nil }
        return adapters[id]?.webView
    }

    public var residentWebViewCount: Int {
        adapters.count
    }

    @discardableResult
    public func openNewTab(urlString: String? = nil, isDisposable: Bool = false) -> BrowserTab {
        let initialURL = urlString ?? "about:newtab"
        let tab = tabManager.createTab(
            urlString: initialURL,
            workspace: workspaceManager.activeKind,
            isDisposable: isDisposable
        )
        if isDisposable {
            privacyEngine.registerDisposableTab(tab.id)
        }
        let adapter = ensureAdapter(for: tab.id, loadInitialURLIfNeeded: false)
        if initialURL == "about:newtab" || initialURL == "about:blank" {
            tabManager.updateTab(id: tab.id, title: "New Tab", urlString: "about:newtab", isLoading: false)
            omniboxText = ""
            canGoBack = false
            canGoForward = false
        } else if let rawURL = NavigationManager.resolveURL(from: initialURL, searchBaseURL: settings.defaultSearchEngineURL) {
            let cleanURL = privacyEngine.sanitizeURLIfNeeded(rawURL, enabled: settings.stripTrackingParameters)
            dispatchLoad(cleanURL, on: adapter, tabID: tab.id)
            omniboxText = cleanURL.absoluteString
        }
        return tab
    }

    @discardableResult
    public func duplicateTab(id: UUID) -> BrowserTab? {
        guard let duplicated = tabManager.duplicateTab(id: id) else { return nil }
        if duplicated.isDisposable {
            privacyEngine.registerDisposableTab(duplicated.id)
        }
        let adapter = ensureAdapter(for: duplicated.id, loadInitialURLIfNeeded: false)
        if let rawURL = NavigationManager.resolveURL(from: duplicated.urlString, searchBaseURL: settings.defaultSearchEngineURL) {
            dispatchLoad(rawURL, on: adapter, tabID: duplicated.id)
        }
        syncActiveState()
        return duplicated
    }

    public func moveTab(from sourceIndex: Int, to destinationIndex: Int) {
        tabManager.moveTab(from: sourceIndex, to: destinationIndex)
    }

    public func closeTab(id: UUID) {
        observations.removeValue(forKey: id)
        if let adapter = adapters.removeValue(forKey: id) {
            adapter.tearDown()
        }
        privacyEngine.unregisterDisposableTab(id)
        Task { await lifecycleManager.snapshotCache.remove(tabID: id) }
        tabManager.closeTab(id: id)
        if tabManager.tabs.isEmpty {
            _ = openNewTab()
        } else {
            syncActiveState()
        }
    }

    public func selectTab(id: UUID) {
        tabManager.selectTab(id: id)
        _ = ensureAdapter(for: id, loadInitialURLIfNeeded: true)
        syncActiveState()
    }

    public func navigate(to input: String) {
        guard let rawURL = NavigationManager.resolveURL(from: input, searchBaseURL: settings.defaultSearchEngineURL),
              let tabID = tabManager.activeTabID else {
            return
        }
        let cleanURL = privacyEngine.sanitizeURLIfNeeded(rawURL, enabled: settings.stripTrackingParameters)
        let adapter = ensureAdapter(for: tabID, loadInitialURLIfNeeded: false)
        omniboxText = cleanURL.absoluteString
        tabManager.updateTab(id: tabID, urlString: cleanURL.absoluteString, isLoading: true)
        dispatchLoad(cleanURL, on: adapter, tabID: tabID)
    }

    private func dispatchLoad(_ url: URL, on adapter: WebKitEngineAdapter, tabID: UUID) {
        navigationRequestCount += 1
        networkEngine.recordNavigation(to: url)
        timingRecorder.markNavigationStart(tabID: tabID, urlString: url.absoluteString)
        adapter.load(url)
    }

    public func goBack() { activeAdapter?.goBack() }
    public func goForward() { activeAdapter?.goForward() }
    public func reload() { activeAdapter?.reload() }
    public func stopLoading() { activeAdapter?.stopLoading() }

    public func switchWorkspace(_ kind: BrowserProfileKind) {
        workspaceManager.selectWorkspace(kind)
        if let existing = tabManager.tabs.first(where: { $0.workspace == kind }) {
            selectTab(id: existing.id)
        } else {
            _ = openNewTab()
        }
    }

    public func completeOnboarding(
        tabLayout: TabLayoutMode,
        verticalSide: VerticalTabSide,
        searchEngine: SearchEngine,
        aiPersonality: AIPersonality,
        themeID: String? = nil,
        appearanceMode: AppearanceMode? = nil
    ) {
        if let themeID {
            themeManager.selectTheme(id: themeID)
        }
        var updated = settings
        updated.tabLayout = tabLayout
        updated.verticalTabSide = verticalSide
        updated.setSearchEngine(searchEngine)
        updated.aiPersonality = aiPersonality
        updated.activeThemeID = themeManager.activeThemeID
        if let appearanceMode {
            updated.appearanceMode = appearanceMode
        }
        updated.hasCompletedOnboarding = true
        settings = updated
        ensureInitialTabIfNeeded()
    }

    public func resetOnboarding() {
        var updated = settings
        updated.hasCompletedOnboarding = false
        settings = updated
    }

    public func applyOperatingMode(_ mode: OperatingMode) {
        var updated = settings
        updated.operatingMode = mode
        if mode == .eco {
            updated.prefetchEnabled = false
            updated.lowBandwidthMode = true
        }
        settings = updated
        suspendExcessInactiveTabs()
    }

    public func applyThemeToAllTabs() {
        let css = resolvedTheme.overrideCSS
        let encoded = WebViewFactory.jsonEncode(css)
        let script = """
        (function() {
            const id = 'lunar-theme-override';
            const parent = document.head || document.documentElement;
            if (!parent) { return; }
            let el = document.getElementById(id);
            if (!el) { el = document.createElement('style'); el.id = id; parent.appendChild(el); }
            el.textContent = \(encoded);
        })();
        """
        for adapter in adapters.values {
            adapter.webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    public func extractActivePageText() async -> String {
        guard let adapter = activeAdapter else { return "" }
        return await adapter.evaluateJavaScriptString("document.body ? document.body.innerText.slice(0, 6000) : ''") ?? ""
    }

    public func findInPage(_ query: String) {
        guard let wv = activeWebView else { return }
        let encoded = WebViewFactory.jsonEncode(query)
        let script = "window.find(\(encoded), false, false, true);"
        wv.evaluateJavaScript(script, completionHandler: nil)
    }

    @discardableResult
    public func suspendExcessInactiveTabs() -> Int {
        let limit = settings.effectiveMaxResidentInactiveTabs()
        let ids = TabLifecycleManager.tabIDsToSuspend(
            tabs: tabManager.tabs,
            activeTabID: tabManager.activeTabID,
            maxResidentInactive: limit
        )
        for id in ids {
            if let adapter = adapters.removeValue(forKey: id) {
                adapter.tearDown()
            }
            tabManager.updateTab(id: id, isSuspended: true, lifecycleState: .hibernated)
        }
        return ids.count
    }

    @discardableResult
    public func optimizeMemoryNow() -> Int {
        let suspended = suspendExcessInactiveTabs()
        Task { await lifecycleManager.snapshotCache.clear() }
        return suspended
    }

    private func ensureAdapter(for tabID: UUID, loadInitialURLIfNeeded: Bool) -> WebKitEngineAdapter {
        if let existing = adapters[tabID] {
            return existing
        }
        let tab = tabManager.tabs.first(where: { $0.id == tabID })
        let workspaceKind = tab?.workspace ?? workspaceManager.activeKind
        let profile = workspaceManager.profiles.first(where: { $0.kind == workspaceKind }) ?? workspaceManager.activeProfile
        let store: WKWebsiteDataStore = (tab?.isDisposable == true)
            ? .nonPersistent()
            : workspaceManager.dataStore(for: workspaceKind)

        let wv = WebViewFactory.makeWebView(
            dataStore: store,
            contentBlocker: contentBlocker,
            contentBlockingEnabled: profile.contentBlockingEnabled,
            cssOverride: resolvedTheme.overrideCSS
        )
        wv.navigationDelegate = self
        let adapter = WebKitEngineAdapter(webView: wv)
        adapters[tabID] = adapter
        attachObservations(to: wv, tabID: tabID)

        if loadInitialURLIfNeeded, let urlStr = tab?.urlString,
           urlStr != "about:newtab", urlStr != "about:blank",
           let url = URL(string: urlStr) {
            dispatchLoad(url, on: adapter, tabID: tabID)
        }
        return adapter
    }

    private func attachObservations(to webView: WKWebView, tabID: UUID) {
        let backObs = webView.observe(\.canGoBack, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, webView === self.activeWebView else { return }
                self.canGoBack = webView.canGoBack
            }
        }
        let fwdObs = webView.observe(\.canGoForward, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, webView === self.activeWebView else { return }
                self.canGoForward = webView.canGoForward
            }
        }
        let loadingObs = webView.observe(\.isLoading, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                self.tabManager.updateTab(id: tabID, isLoading: webView.isLoading)
            }
        }
        let titleObs = webView.observe(\.title, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, let t = webView.title, !t.isEmpty else { return }
                self.tabManager.updateTab(id: tabID, title: t)
            }
        }
        let urlObs = webView.observe(\.url, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, let urlStr = webView.url?.absoluteString, !urlStr.isEmpty else { return }
                self.tabManager.updateTab(id: tabID, urlString: urlStr)
                if webView === self.activeWebView {
                    self.omniboxText = urlStr
                }
            }
        }
        observations[tabID] = [backObs, fwdObs, loadingObs, titleObs, urlObs]
    }

    private func tabID(for webView: WKWebView) -> UUID? {
        adapters.first(where: { $0.value.webView === webView })?.key
    }

    private func syncActiveState() {
        guard let adapter = activeAdapter else { return }
        canGoBack = adapter.canGoBack
        canGoForward = adapter.canGoForward
        if let activeURL = tabManager.activeTab?.urlString,
           activeURL == "about:newtab" || activeURL == "about:blank" {
            omniboxText = ""
        } else if let urlStr = adapter.currentURL?.absoluteString {
            omniboxText = urlStr
        }
    }
}

extension BrowserController: WKNavigationDelegate {
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(NavigationManager.isAllowedScheme(url) ? .allow : .cancel)
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let id = tabID(for: webView) {
            tabManager.updateTab(id: id, urlString: webView.url?.absoluteString, isLoading: true)
        }
        if webView === activeWebView { syncActiveState() }
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let id = tabID(for: webView) {
            timingRecorder.markResponseCommitted(tabID: id)
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let id = tabID(for: webView) {
            tabManager.updateTab(id: id, title: webView.title, urlString: webView.url?.absoluteString, isLoading: false)
            // Read-only W3C Navigation Timing query (DOMContentLoaded is NOT visual readiness).
            webView.evaluateJavaScript(
                "(function(){const e=performance.getEntriesByType('navigation')[0];return e?e.domContentLoadedEventEnd:null;})()"
            ) { [weak self] value, _ in
                Task { @MainActor [weak self] in
                    let dcl = (value as? NSNumber)?.doubleValue
                    self?.timingRecorder.markLoadFinished(tabID: id, domContentLoadedMs: dcl)
                }
            }
        }
        if webView === activeWebView { syncActiveState() }
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}
