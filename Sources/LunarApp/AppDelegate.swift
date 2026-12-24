import AppKit
import BrowserCore
import Shared
import UI

@MainActor
public final class LunarAppDelegate: NSObject, NSApplicationDelegate {
    public let browserController: BrowserController
    public let uiState = LunarUIState()
    private var lastExternalURL: (url: String, timestamp: Date)?

    public override init() {
        let settings = SettingsStore.load()
        self.browserController = BrowserController(
            settings: settings,
            deferInitialTab: !settings.hasCompletedOnboarding
        )
        self.uiState.showOnboarding = !settings.hasCompletedOnboarding
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if !uiState.showOnboarding {
            browserController.ensureInitialTabIfNeeded()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            openExternalURL(url)
        }
    }

    public func openExternalURL(_ url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "http" || scheme == "https" || scheme == "file" else { return }

        let urlStr = url.absoluteString
        let now = Date()
        // Deduplicate if both SwiftUI `onOpenURL` and `NSApplicationDelegate` deliver the same event.
        if let last = lastExternalURL, last.url == urlStr, now.timeIntervalSince(last.timestamp) < 0.4 {
            return
        }
        lastExternalURL = (urlStr, now)

        if uiState.showOnboarding {
            var updated = browserController.settings
            updated.hasCompletedOnboarding = true
            browserController.settings = updated
            uiState.showOnboarding = false
        }
        _ = browserController.openNewTab(urlString: urlStr, isDisposable: false)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        if !flag {
            NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
        }
        return true
    }
}
