import AppKit
import BrowserEngineAdapter
import Foundation
import NetworkEngine
import PrivacyEngine
import Shared
import WebKit

/// Central browser controller owning tabs, workspaces, engine adapters, privacy/network engines,
/// content blocker, theme overrides, and WebViews.
@MainActor
public final class BrowserController: NSObject, ObservableObject {
    @Published public var omniboxText: String = ""
    @Published public var canGoBack: Bool = false
    @Published public var canGoForward: Bool = false
    @Published public var lastNavigationError: String?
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
    public let privacyEngine: PrivacyEngine
    public let networkEngine: NetworkEngine
    public let timingRecorder: NavigationTimingRecorder
    public let downloadManager: DownloadManager
    public let quickActionsStore: QuickActionsStore
    public let profileManager: LunarProfileManager
    public let extensionsManager: LunarExtensionsManager
    public let updater: LunarUpdater

    /// Memorable short phrases shown on Stealth Mode start screens instead of "Lunar."
    public static let stealthPhrases: [String] = [
        "Stealth time?",
        "Off the record.",
        "Vanish mode.",
        "Zero trace.",
        "Quietly yours.",
        "Gone dark.",
        "Shadow session."
    ]

    /// Counts explicit `load(_:)` calls dispatched to adapters (used for regression verification).
    public private(set) var navigationRequestCount: Int = 0

    private var adapters: [UUID: WebKitEngineAdapter] = [:]
    private var observations: [UUID: [NSKeyValueObservation]] = [:]
    private var tabErrors: [UUID: String] = [:]
    private var crashCountByTab: [UUID: Int] = [:]
    /// Isolated non-persistent store shared only among active Stealth tabs; cleared when last closes.
    private var stealthDataStore: WKWebsiteDataStore?

    public var hasActiveStealthDataStore: Bool {
        stealthDataStore != nil
    }

    public init(
        workspaceManager: WorkspaceManager = WorkspaceManager(),
        tabManager: TabManager = TabManager(),
        privacyEngine: PrivacyEngine = PrivacyEngine(),
        networkEngine: NetworkEngine? = nil,
        settings: AppSettings = SettingsStore.load(),
        deferInitialTab: Bool = false,
        timingRecorder: NavigationTimingRecorder = NavigationTimingRecorder(),
        profileManager: LunarProfileManager = LunarProfileManager(),
        extensionsManager: LunarExtensionsManager = LunarExtensionsManager()
    ) {
        self.workspaceManager = workspaceManager
        self.tabManager = tabManager
        self.contentBlocker = ContentBlocker()
        self.lifecycleManager = TabLifecycleManager(maxSnapshotEntries: settings.maxSnapshotCacheEntries)
        self.privacyEngine = privacyEngine
        self.networkEngine = networkEngine ?? NetworkEngine(
            prefetchEnabled: settings.prefetchEnabled,
            lowBandwidthMode: settings.lowBandwidthMode
        )
        self.timingRecorder = timingRecorder
        self.downloadManager = DownloadManager()
        if let savedPath = settings.downloadDirectoryPath, !savedPath.isEmpty {
            let dirURL = URL(fileURLWithPath: savedPath, isDirectory: true)
            if FileManager.default.fileExists(atPath: dirURL.path) {
                self.downloadManager.destinationDirectory = dirURL
            }
        }
        self.quickActionsStore = QuickActionsStore()
        self.profileManager = profileManager
        self.extensionsManager = extensionsManager
        self.updater = LunarUpdater()
        self.settings = settings
        super.init()

        // Silently check GitHub Releases for updates when running as the packaged .app (never in unit tests).
        if Bundle.main.bundleURL.pathExtension == "app" {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                self?.updater.checkForUpdates(promptIfAvailable: true)
            }
        }

        // Allow extension popups (e.g. Proton auth / Next buttons opening new tabs) to open cleanly inside Lunar.
        self.extensionsManager.onOpenURLInNewTab = { [weak self] url in
            _ = self?.openNewTab(urlString: url.absoluteString, isDisposable: false)
        }

        // Warm persistent content rule list immediately on launch (lookup before compile).
        contentBlocker.preload()

        lifecycleManager.onMemoryPressureTrim = { [weak self] in
            self?.suspendExcessInactiveTabs()
        }

        // Energy efficiency: hibernate excess inactive tabs when Lunar resigns active.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      self.settings.operatingMode == .eco || self.settings.operatingMode.isLiteUI else {
                    return
                }
                self.suspendExcessInactiveTabs()
            }
        }

        if !deferInitialTab && settings.hasCompletedOnboarding && tabManager.tabs.isEmpty {
            _ = openNewTab(urlString: "about:newtab")
        }
    }

    public func ensureInitialTabIfNeeded() {
        if tabManager.tabs.isEmpty {
            _ = openNewTab(urlString: "about:newtab")
        }
    }

    public func setAppearanceMode(_ mode: AppearanceMode) {
        var updated = settings
        updated.appearanceMode = mode
        settings = updated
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
            lastNavigationError = nil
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
        tabErrors.removeValue(forKey: id)
        if let adapter = adapters.removeValue(forKey: id) {
            adapter.tearDown()
        }
        privacyEngine.unregisterDisposableTab(id)
        if privacyEngine.disposableTabIDs.isEmpty {
            // Destroy temporary Stealth data store when final private session closes.
            stealthDataStore = nil
        }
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
        objectWillChange.send()
        dispatchLoad(cleanURL, on: adapter, tabID: tabID)
    }

    private func dispatchLoad(_ url: URL, on adapter: WebKitEngineAdapter, tabID: UUID) {
        tabErrors.removeValue(forKey: tabID)
        if tabManager.activeTabID == tabID {
            lastNavigationError = nil
        }
        navigationRequestCount += 1
        networkEngine.recordNavigation(to: url)
        timingRecorder.markNavigationStart(tabID: tabID, urlString: url.absoluteString)
        adapter.webView.layoutSubtreeIfNeeded()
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
        appearanceMode: AppearanceMode? = nil
    ) {
        var updated = settings
        updated.tabLayout = tabLayout
        updated.verticalTabSide = verticalSide
        updated.setSearchEngine(searchEngine)
        updated.aiPersonality = aiPersonality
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
        if mode == .eco || mode == .lite || mode == .litePro {
            updated.prefetchEnabled = false
            updated.lowBandwidthMode = true
        }
        settings = updated
        suspendExcessInactiveTabs()
    }

    public func setDownloadDirectory(_ url: URL) {
        downloadManager.destinationDirectory = url
        var updated = settings
        updated.downloadDirectoryPath = url.path
        settings = updated
    }

    public func applyThemeToAllTabs() {}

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

    public func clearCookiesAndSiteData(completion: (@MainActor () -> Void)? = nil) {
        let store = workspaceManager.dataStore(for: workspaceManager.activeKind)
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.removeData(ofTypes: types, modifiedSince: .distantPast) {
            Task { @MainActor in
                completion?()
            }
        }
    }

    public func clearCookiesOnly(completion: (@MainActor () -> Void)? = nil) {
        let store = workspaceManager.dataStore(for: workspaceManager.activeKind)
        let cookieTypes: Set<String> = [WKWebsiteDataTypeCookies]
        store.removeData(ofTypes: cookieTypes, modifiedSince: .distantPast) {
            Task { @MainActor in
                completion?()
            }
        }
    }

    public func openAccountProvider(_ provider: ConnectedAccountProvider, openManageIfLinked: Bool = true) {
        let acct = profileManager.account(for: provider)
        let targetURL = (openManageIfLinked && acct.isLinked) ? provider.manageURL : provider.signInURL
        _ = openNewTab(urlString: targetURL.absoluteString, isDisposable: false)
    }

    /// Opens macOS System Settings directly to the Apple Account pane; falls back to account.apple.com.
    public func openAppleIDSystemSettings() {
        if let settingsURL = ConnectedAccountProvider.appleID.systemSettingsURL,
           NSWorkspace.shared.open(settingsURL) {
            return
        }
        openAccountProvider(.appleID, openManageIfLinked: false)
    }

    public func randomStealthPhrase() -> String {
        Self.stealthPhrases.randomElement() ?? "Stealth time?"
    }

    private func ensureAdapter(for tabID: UUID, loadInitialURLIfNeeded: Bool) -> WebKitEngineAdapter {
        if let existing = adapters[tabID] {
            return existing
        }
        let tab = tabManager.tabs.first(where: { $0.id == tabID })
        let workspaceKind = tab?.workspace ?? workspaceManager.activeKind
        let profile = workspaceManager.profiles.first(where: { $0.kind == workspaceKind }) ?? workspaceManager.activeProfile
        let store: WKWebsiteDataStore
        if tab?.isDisposable == true {
            if let existingStealth = stealthDataStore {
                store = existingStealth
            } else {
                let fresh = WKWebsiteDataStore.nonPersistent()
                stealthDataStore = fresh
                store = fresh
            }
        } else {
            store = workspaceManager.dataStore(for: workspaceKind)
        }

        let wv = WebViewFactory.makeWebView(
            dataStore: store,
            contentBlocker: contentBlocker,
            contentBlockingEnabled: profile.contentBlockingEnabled,
            cssOverride: "",
            webExtensionController: tab?.isDisposable == true ? nil : extensionsManager.webExtensionController
        )
        wv.navigationDelegate = self
        wv.uiDelegate = self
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
                let value = webView.canGoBack
                if self.canGoBack != value { self.canGoBack = value }
            }
        }
        let fwdObs = webView.observe(\.canGoForward, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, webView === self.activeWebView else { return }
                let value = webView.canGoForward
                if self.canGoForward != value { self.canGoForward = value }
            }
        }
        let loadingObs = webView.observe(\.isLoading, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                let value = webView.isLoading
                if self.tabManager.tabs.first(where: { $0.id == tabID })?.isLoading != value {
                    self.tabManager.updateTab(id: tabID, isLoading: value)
                }
            }
        }
        let titleObs = webView.observe(\.title, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, let t = webView.title, !t.isEmpty else { return }
                if self.tabManager.tabs.first(where: { $0.id == tabID })?.title != t {
                    self.tabManager.updateTab(id: tabID, title: t)
                }
            }
        }
        let urlObs = webView.observe(\.url, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, let urlStr = webView.url?.absoluteString, !urlStr.isEmpty else { return }
                if self.tabManager.tabs.first(where: { $0.id == tabID })?.urlString != urlStr {
                    self.tabManager.updateTab(id: tabID, urlString: urlStr)
                }
                if webView === self.activeWebView, self.omniboxText != urlStr {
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
        guard let activeID = tabManager.activeTabID else {
            lastNavigationError = nil
            return
        }
        lastNavigationError = tabErrors[activeID]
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
        if NavigationManager.isExternalAppScheme(url) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        if !NavigationManager.isAllowedScheme(url) {
            decisionHandler(.cancel)
            return
        }
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        if let http = navigationResponse.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().contains("attachment") {
            decisionHandler(.download)
            return
        }
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let id = tabID(for: webView) {
            tabManager.updateTab(id: id, urlString: webView.url?.absoluteString, isLoading: true)
        }
        if webView === activeWebView { syncActiveState() }
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let id = tabID(for: webView) {
            tabErrors.removeValue(forKey: id)
            if webView === activeWebView { lastNavigationError = nil }
            timingRecorder.markResponseCommitted(tabID: id)
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.needsDisplay = true
        if let id = tabID(for: webView) {
            let tab = tabManager.tabs.first(where: { $0.id == id })
            let urlStr = webView.url?.absoluteString
            tabManager.updateTab(id: id, title: webView.title, urlString: urlStr, isLoading: false)
            if let url = webView.url {
                let query = LunarProfileManager.extractSearchQuery(from: url)
                profileManager.recordVisit(
                    urlString: url.absoluteString,
                    title: webView.title,
                    searchQuery: query,
                    isStealth: tab?.isDisposable == true
                )
            }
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
        guard let id = tabID(for: webView) else { return }
        let count = (crashCountByTab[id] ?? 0) + 1
        crashCountByTab[id] = count
        if count <= 2 {
            webView.reload()
        } else {
            let msg = "Page crashed repeatedly. Reload manually to try again."
            tabErrors[id] = msg
            if webView === activeWebView { lastNavigationError = msg }
        }
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(webView: webView, error: error)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationFailure(webView: webView, error: error)
    }

    private func handleNavigationFailure(webView: WKWebView, error: Error) {
        let nsError = error as NSError
        // Ignore benign cancellation or WebKit frame-load interruption (code 102: redirects, downloads, superseded loads).
        if (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
            || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102) {
            return
        }
        if let id = tabID(for: webView) {
            tabManager.updateTab(id: id, isLoading: false)
            tabErrors[id] = nsError.localizedDescription
        }
        if webView === activeWebView {
            lastNavigationError = nsError.localizedDescription
        }
        LunarLogger.browser.error("Navigation failed (\(nsError.code)): \(nsError.localizedDescription)")
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        let url = navigationAction.request.url ?? URL(string: "about:blank")!
        let suggested = url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent
        let scheme = url.scheme?.lowercased() ?? ""
        let method = (navigationAction.request.httpMethod ?? "GET").uppercased()
        let isStealth = tabID(for: webView).flatMap { id in tabManager.tabs.first(where: { $0.id == id })?.isDisposable } ?? false
        if (scheme == "http" || scheme == "https") && method == "GET" && !isStealth {
            download.cancel { _ in }
            handoffDownloadToURLSession(url: url, suggestedFilename: suggested, expectedBytes: 0, webView: webView)
        } else {
            // Preserve Stealth isolation, POST bodies, and one-time download links via native WKDownload.
            downloadManager.trackDownload(download, suggestedFilename: suggested, sourceURL: url)
        }
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        let url = navigationResponse.response.url ?? URL(string: "about:blank")!
        let suggested = navigationResponse.response.suggestedFilename ?? (url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent)
        // Always use native WKDownload for navigationResponse so POST/one-time links and Stealth sessions never replay.
        downloadManager.trackDownload(download, suggestedFilename: suggested, sourceURL: url)
    }

    private func handoffDownloadToURLSession(url: URL, suggestedFilename: String, expectedBytes: Int64, webView: WKWebView) {
        let cookieStore = webView.configuration.websiteDataStore.httpCookieStore
        let userAgent = webView.customUserAgent
        let isHTTPS = url.scheme?.lowercased() == "https"
        let reqPath = url.path.isEmpty ? "/" : url.path
        cookieStore.getAllCookies { [weak self] cookies in
            let matching = cookies.filter { cookie in
                guard let host = url.host?.lowercased() else { return false }
                if cookie.isSecure && !isHTTPS { return false }
                if let exp = cookie.expiresDate, exp < Date() { return false }
                let rawDomain = cookie.domain.lowercased()
                let domainMatches: Bool
                if rawDomain.hasPrefix(".") {
                    let clean = String(rawDomain.dropFirst())
                    domainMatches = host == clean || host.hasSuffix(".\(clean)")
                } else {
                    domainMatches = host == rawDomain
                }
                guard domainMatches else { return false }
                let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
                return reqPath == cookiePath || reqPath.hasPrefix(cookiePath.hasSuffix("/") ? cookiePath : cookiePath + "/")
            }
            Task { @MainActor [weak self] in
                self?.downloadManager.startURLSessionDownload(
                    url: url,
                    suggestedFilename: suggestedFilename,
                    expectedBytes: expectedBytes,
                    cookies: matching,
                    userAgent: userAgent
                )
            }
        }
    }
}

extension BrowserController: WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard navigationAction.targetFrame == nil,
              let url = navigationAction.request.url else {
            return nil
        }
        if NavigationManager.isExternalAppScheme(url) {
            confirmAndOpenExternalURL(url)
            return nil
        }
        guard NavigationManager.isAllowedScheme(url) else {
            return nil
        }
        let sourceID = tabID(for: webView)
        let isStealth = sourceID.flatMap { id in tabManager.tabs.first(where: { $0.id == id })?.isDisposable } ?? false
        _ = openNewTab(urlString: url.absoluteString, isDisposable: isStealth)
        return nil
    }

    public func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.begin { response in
            Task { @MainActor in
                completionHandler(response == .OK ? panel.urls : nil)
            }
        }
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Lunar"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        completionHandler()
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor (Bool) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Lunar"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor (String?) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Lunar"
        alert.informativeText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        completionHandler(alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil)
    }

    private func confirmAndOpenExternalURL(_ url: URL) {
        let alert = NSAlert()
        alert.messageText = "Open External App?"
        alert.informativeText = "Allow Lunar to open \(url.scheme ?? "external") link: \(url.absoluteString)?"
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(url)
        }
    }
}
