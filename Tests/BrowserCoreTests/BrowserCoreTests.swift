import BrowserCore
import Foundation
import NetworkEngine
import PrivacyEngine
import Shared
import Testing
import ThemeEngine
import VideoEngine

@Suite("BrowserCore & VideoEngine Tests")
struct BrowserCoreTests {

    @Test("NavigationManager resolves URLs and search queries safely")
    func navigationURLResolution() {
        #expect(NavigationManager.resolveURL(from: "https://apple.com")?.absoluteString == "https://apple.com")
        #expect(NavigationManager.resolveURL(from: "developer.apple.com")?.absoluteString == "https://developer.apple.com")
        let search = NavigationManager.resolveURL(from: "swift metal fx")
        #expect(search?.absoluteString.contains("duckduckgo.com/?q=swift%20metal%20fx") == true)
        #expect(NavigationManager.resolveURL(from: "   ") == nil)
    }

    @Test("TabManager creates, selects, and closes tabs cleanly")
    @MainActor
    func tabManagerLifecycle() {
        let manager = TabManager()
        let t1 = manager.createTab(urlString: "https://a.example", workspace: .default)
        let t2 = manager.createTab(urlString: "https://b.example", workspace: .work)
        #expect(manager.tabs.count == 2)
        #expect(manager.activeTabID == t2.id)

        manager.selectTab(id: t1.id)
        #expect(manager.activeTabID == t1.id)

        manager.closeTab(id: t1.id)
        #expect(manager.tabs.count == 1)
        #expect(manager.activeTabID == t2.id)
    }

    @Test("TabLifecycleManager selects only excess inactive tabs for suspension")
    func tabSuspensionSelection() {
        let now = Date()
        let active = BrowserTab(title: "Active", lastActiveAt: now)
        let recent = BrowserTab(title: "Recent", lastActiveAt: now.addingTimeInterval(-10))
        let older = BrowserTab(title: "Older", lastActiveAt: now.addingTimeInterval(-300))
        let oldest = BrowserTab(title: "Oldest", lastActiveAt: now.addingTimeInterval(-600))

        let toSuspend = TabLifecycleManager.tabIDsToSuspend(
            tabs: [active, recent, older, oldest],
            activeTabID: active.id,
            maxResidentInactive: 1
        )
        #expect(Set(toSuspend) == Set([older.id, oldest.id]))
    }

    @Test("WorkspaceManager isolates profile identifiers and caches data stores")
    @MainActor
    func workspaceIsolation() {
        let wm = WorkspaceManager()
        #expect(wm.profiles.count == 3)
        let d1 = wm.dataStore(for: .default)
        let d2 = wm.dataStore(for: .default)
        #expect(d1 === d2)
        let w1 = wm.dataStore(for: .work)
        #expect(w1 !== d1)
    }

    @Test("UltrawideController detects >= 2.1 displays and computes modes")
    func ultrawideGeometry() {
        #expect(UltrawideController.isUltrawide(displaySize: CGSize(width: 3440, height: 1440)) == true)
        #expect(UltrawideController.isUltrawide(displaySize: CGSize(width: 1920, height: 1080)) == false)

        let stretch = UltrawideController.computeTransform(
            videoSize: CGSize(width: 1920, height: 1080),
            displaySize: CGSize(width: 3440, height: 1440),
            mode: .ultrawideStretch
        )
        #expect(stretch.scaleX > 1.2)
        #expect(stretch.distortionWarning != nil)

        let native = UltrawideController.computeTransform(
            videoSize: CGSize(width: 1920, height: 1080),
            displaySize: CGSize(width: 3440, height: 1440),
            mode: .nativeAspect
        )
        #expect(native.scaleX == 1.0)
        #expect(native.scaleY == 1.0)
    }

    @Test("VideoGeometryPayload validates structured bridge dictionary")
    func videoGeometryValidation() {
        let valid: [String: Any] = [
            "videoID": "v1",
            "videoWidth": 1920.0,
            "videoHeight": 1080.0,
            "rectX": 0.0,
            "rectY": 0.0,
            "rectWidth": 1280.0,
            "rectHeight": 720.0,
            "isFullscreen": true,
            "isPlaying": true,
            "devicePixelRatio": 2.0
        ]
        let parsed = VideoGeometryPayload.parse(from: valid)
        #expect(parsed?.videoWidth == 1920.0)
        #expect(parsed?.isFullscreen == true)
        #expect(VideoGeometryPayload.parse(from: ["bad": true]) == nil)
    }

    @Test("TabLifecycleManager honors audio, call, download, and pin safeguards")
    func hibernationSafeguards() {
        let now = Date()
        let active = BrowserTab(title: "Active", lastActiveAt: now)
        let pinned = BrowserTab(title: "Pinned", lastActiveAt: now.addingTimeInterval(-900), isPinned: true)
        let audio = BrowserTab(title: "Audio", lastActiveAt: now.addingTimeInterval(-800), isPlayingAudio: true)
        let call = BrowserTab(title: "Call", lastActiveAt: now.addingTimeInterval(-700), hasActiveCall: true)
        let download = BrowserTab(title: "DL", lastActiveAt: now.addingTimeInterval(-600), hasActiveDownload: true)
        let eligible = BrowserTab(title: "Eligible", lastActiveAt: now.addingTimeInterval(-500))

        let toSuspend = TabLifecycleManager.tabIDsToSuspend(
            tabs: [active, pinned, audio, call, download, eligible],
            activeTabID: active.id,
            maxResidentInactive: 0
        )
        #expect(toSuspend == [eligible.id])
    }

    @Test("TabSnapshotCache enforces bounded LRU eviction")
    func snapshotCacheEviction() async {
        let cache = TabSnapshotCache(maxEntries: 2)
        let id1 = UUID(), id2 = UUID(), id3 = UUID()
        await cache.store(tabID: id1, data: Data(repeating: 1, count: 16))
        await cache.store(tabID: id2, data: Data(repeating: 2, count: 16))
        _ = await cache.fetch(tabID: id1) // touch id1 so id2 becomes LRU
        await cache.store(tabID: id3, data: Data(repeating: 3, count: 16))
        #expect(await cache.count() == 2)
        #expect(await cache.fetch(tabID: id1) != nil)
        #expect(await cache.fetch(tabID: id3) != nil)
        #expect(await cache.fetch(tabID: id2) == nil)
    }

    @Test("TabManager supports duplicating and reordering tabs")
    @MainActor
    func tabDuplicateAndMove() {
        let manager = TabManager()
        let t1 = manager.createTab(urlString: "https://one.example", workspace: .default)
        let t2 = manager.createTab(urlString: "https://two.example", workspace: .default)
        let dup = manager.duplicateTab(id: t1.id)
        #expect(dup != nil)
        #expect(dup?.urlString == t1.urlString)
        #expect(manager.tabs.count == 3)
        manager.moveTab(from: 2, to: 0)
        #expect(manager.tabs[0].id == dup?.id)
        #expect(manager.tabs[2].id == t2.id)
    }

    @Test("PrivacyEngine strips tracking parameters and tracks disposable tabs")
    @MainActor
    func privacyTrackingParamStrip() {
        let url = URL(string: "https://example.com/article?id=42&utm_source=news&fbclid=abc123&gclid=xyz")!
        let (clean, removed) = PrivacyEngine.stripTrackingParameters(from: url)
        #expect(removed == 3)
        #expect(clean.absoluteString == "https://example.com/article?id=42")

        let engine = PrivacyEngine()
        let tabID = UUID()
        engine.registerDisposableTab(tabID)
        #expect(engine.diagnostics().disposableSessionsActive == 1)
        engine.unregisterDisposableTab(tabID)
        #expect(engine.diagnostics().disposableSessionsActive == 0)
    }

    @Test("NetworkEngine and OperatingMode enforce eco policies")
    @MainActor
    func networkAndOperatingMode() {
        let network = NetworkEngine(prefetchEnabled: true, lowBandwidthMode: false)
        #expect(network.shouldPrefetch(operatingMode: .balanced) == true)
        #expect(network.shouldPrefetch(operatingMode: .eco) == false)

        var settings = AppSettings.default
        settings.operatingMode = .eco
        #expect(settings.effectiveMaxResidentInactiveTabs(lowPowerMode: false) <= OperatingMode.eco.maxResidentInactiveTabs)
    }

    @Test("SearchEngine templates and onboarding state persist cleanly")
    func onboardingAndSearchEngines() {
        var settings = AppSettings.default
        #expect(settings.hasCompletedOnboarding == false)
        for engine in SearchEngine.allCases {
            settings.setSearchEngine(engine)
            #expect(settings.defaultSearchEngineURL == engine.baseSearchURL)
            #expect(settings.defaultSearchEngineURL.hasPrefix("https://"))
        }
        settings.hasCompletedOnboarding = true
        #expect(settings.hasCompletedOnboarding == true)
    }

    @Test("BrowserController defers initial tab creation until onboarding finishes")
    @MainActor
    func deferInitialTabUntilOnboardingComplete() {
        let freshSettings = AppSettings(hasCompletedOnboarding: false)
        let controller = BrowserController(settings: freshSettings, deferInitialTab: true)
        #expect(controller.tabManager.tabs.isEmpty == true)
        #expect(controller.residentWebViewCount == 0)

        controller.completeOnboarding(
            tabLayout: .vertical,
            verticalSide: .left,
            searchEngine: .brave,
            aiPersonality: .balanced,
            themeID: "lunar-paper",
            appearanceMode: .light
        )
        #expect(controller.settings.hasCompletedOnboarding == true)
        #expect(controller.settings.activeThemeID == "lunar-paper")
        #expect(controller.settings.appearanceMode == .light)
        #expect(controller.tabManager.tabs.count == 1)
    }

    @Test("openNewTab, duplicateTab, and navigate dispatch exactly one load each")
    @MainActor
    func singleLoadPerNewAndDuplicatedTab() {
        let controller = BrowserController(settings: AppSettings(hasCompletedOnboarding: true), deferInitialTab: true)
        #expect(controller.navigationRequestCount == 0)

        let tab1 = controller.openNewTab(urlString: "https://example.com/")
        #expect(controller.navigationRequestCount == 1)

        let tab2 = controller.duplicateTab(id: tab1.id)!
        #expect(controller.navigationRequestCount == 2)

        // Selecting an already-resident tab must NOT trigger another load.
        controller.selectTab(id: tab1.id)
        #expect(controller.navigationRequestCount == 2)

        controller.navigate(to: "https://example.org/")
        #expect(controller.navigationRequestCount == 3)
        #expect(tab2.id != tab1.id)
    }

    @Test("activeWebView and activeAdapter getters have no side effects")
    @MainActor
    func readOnlyActiveWebViewGetterNoSideEffects() {
        let controller = BrowserController(settings: AppSettings(hasCompletedOnboarding: false), deferInitialTab: true)
        #expect(controller.activeWebView == nil)
        #expect(controller.activeAdapter == nil)
        #expect(controller.residentWebViewCount == 0)

        // Tab metadata without an adapter should stay nil on read-only getter access.
        let t = controller.tabManager.createTab(urlString: "https://example.com/", workspace: .default)
        #expect(controller.activeWebView == nil)
        #expect(controller.residentWebViewCount == 0)
        #expect(t.urlString == "https://example.com/")
    }

    @Test("WebViewFactory skips empty or comment-only theme CSS injection")
    @MainActor
    func conditionalCSSInjectionNoEmptyRules() {
        #expect(WebViewFactory.hasMeaningfulCSS("") == false)
        #expect(WebViewFactory.hasMeaningfulCSS("   \n\t  ") == false)
        #expect(WebViewFactory.hasMeaningfulCSS("/* just a comment */") == false)
        #expect(WebViewFactory.hasMeaningfulCSS("body { color-scheme: dark; }") == true)
    }

    @Test("NavigationTimingRecorder tracks distinct phases without conflating DCL with visual readiness")
    @MainActor
    func navigationTimingPhases() {
        let launch = Date(timeIntervalSince1970: 1000)
        let navStart = Date(timeIntervalSince1970: 1001.0)
        let commit = Date(timeIntervalSince1970: 1001.25)
        let finish = Date(timeIntervalSince1970: 1002.1)

        let recorder = NavigationTimingRecorder(appLaunchTimestamp: launch)
        let tabID = UUID()
        recorder.markNavigationStart(tabID: tabID, urlString: "https://example.com/", at: navStart)
        recorder.markResponseCommitted(tabID: tabID, at: commit)
        let completed = recorder.markLoadFinished(tabID: tabID, domContentLoadedMs: 620.0, at: finish)

        #expect(completed != nil)
        #expect(completed?.appLaunchTimestamp == launch)
        #expect(completed?.navigationStartAt == navStart)
        #expect(completed?.responseStartAt == commit)
        #expect(completed?.domContentLoadedMs == 620.0)
        #expect(completed?.loadCompleteAt == finish)
        #expect(abs((completed?.timeToFirstCommitMs ?? 0) - 250.0) < 0.1)
        #expect(abs((completed?.totalLoadMs ?? 0) - 1100.0) < 0.1)
        #expect(recorder.records.count == 1)
    }

    @Test("Stealth Mode creates isolated store and destroys it when final private tab closes")
    @MainActor
    func stealthModeIsolationAndDestruction() {
        let controller = BrowserController(settings: AppSettings(hasCompletedOnboarding: true), deferInitialTab: true)
        #expect(controller.hasActiveStealthDataStore == false)

        let normalTab = controller.openNewTab(urlString: "about:newtab")
        #expect(controller.hasActiveStealthDataStore == false)

        let stealthTab = controller.openNewTab(urlString: "about:newtab", isDisposable: true)
        #expect(controller.hasActiveStealthDataStore == true)
        #expect(stealthTab.isDisposable == true)

        controller.closeTab(id: stealthTab.id)
        #expect(controller.hasActiveStealthDataStore == false)
        #expect(controller.tabManager.tabs.contains(where: { $0.id == normalTab.id }) == true)
    }

    @Test("Stealth Mode phrases are short and distinct from Lunar brand header")
    @MainActor
    func stealthPhrasesShortAndMemorable() {
        #expect(BrowserController.stealthPhrases.count >= 5)
        for phrase in BrowserController.stealthPhrases {
            #expect(!phrase.isEmpty)
            #expect(phrase.count <= 20)
            #expect(phrase != "Lunar.")
        }
    }

    @Test("DownloadManager handles duplicate filenames and clears completed items")
    @MainActor
    func downloadManagerCollisionAndLifecycle() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("lunar-dl-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let existing = tmp.appendingPathComponent("report.pdf")
        try Data("ok".utf8).write(to: existing)

        let dm = DownloadManager(destinationDirectory: tmp)
        let candidate = dm.uniqueDestinationURL(for: "report.pdf")
        #expect(candidate.lastPathComponent == "report (1).pdf")

        let rec = dm.recordSimulated(filename: "a.zip", sourceURL: URL(string: "https://example.com/a.zip")!, destinationURL: existing, status: .completed)
        #expect(dm.downloads.count == 1)
        #expect(rec.status == .completed)
        dm.clearCompleted()
        #expect(dm.downloads.isEmpty == true)
    }

    @Test("QuickActionsStore detects shortcut conflicts and persists defaults reset")
    @MainActor
    func quickActionsCustomizationAndConflictDetection() {
        let suiteName = "com.lunar.tests.quickactions.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = QuickActionsStore(defaults: defaults)
        #expect(store.actions.count >= 8)

        let conflict = store.updateShortcut("⌘T", for: "close-tab")
        #expect(conflict == "new-tab")

        let noConflict = store.updateShortcut("⌘⇧X", for: "close-tab")
        #expect(noConflict == nil)

        store.setEnabled(false, for: "close-tab")
        #expect(store.enabledActions.contains(where: { $0.id == "close-tab" }) == false)

        store.resetToDefaults()
        #expect(store.actions.first(where: { $0.id == "close-tab" })?.shortcut == "⌘W")
        #expect(store.actions.first(where: { $0.id == "close-tab" })?.isEnabled == true)
    }

    @Test("Optional integrations report honest statuses and official download links")
    func optionalIntegrationsGracefulFallback() {
        let proton = OptionalIntegrations.protonVPNStatus()
        let bitwarden = OptionalIntegrations.bitwardenStatus()
        let ublock = OptionalIntegrations.uBlockOriginLiteStatus()

        #expect(proton.bundleIdentifier == OptionalIntegrations.protonVPNBundleID)
        #expect(proton.downloadURL.absoluteString == "https://protonvpn.com/download-macos")
        #expect(bitwarden.bundleIdentifier == OptionalIntegrations.bitwardenBundleID)
        #expect(bitwarden.downloadURL.absoluteString == "https://bitwarden.com/download/")
        #expect(ublock.downloadURL.absoluteString == "https://apps.apple.com/app/ublock-origin-lite/id6745342698")
        #expect(ublock.downloadLabel == "App Store")
        #expect(!proton.limitationNote.isEmpty)
        #expect(!bitwarden.limitationNote.isEmpty)
        #expect(!ublock.limitationNote.isEmpty)
    }

    @Test("WorkspaceManager creates, persists, selects, and deletes custom workspaces")
    @MainActor
    func customWorkspaceCRUDAndPersistence() {
        let suiteName = "com.lunar.tests.workspaces.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let wm1 = WorkspaceManager(defaults: defaults)
        let ws = wm1.addCustomWorkspace(name: "Research")!
        #expect(wm1.customWorkspaces.count == 1)
        #expect(wm1.activeCustomWorkspaceID == ws.id)

        // Reload from same UserDefaults to verify persistence across relaunch.
        let wm2 = WorkspaceManager(defaults: defaults)
        #expect(wm2.customWorkspaces.first?.name == "Research")
        wm2.removeCustomWorkspace(id: ws.id)
        #expect(wm2.customWorkspaces.isEmpty == true)
    }
}
