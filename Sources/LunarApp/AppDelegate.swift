import AppKit
import BrowserCore
import Shared
import ThemeEngine
import UI

@MainActor
public final class LunarAppDelegate: NSObject, NSApplicationDelegate {
    public let browserController: BrowserController
    public let uiState = LunarUIState()

    public override init() {
        var settings = SettingsStore.load()
        // Keep the Liquid Glass shell focused: no stale popovers or forced onboarding block.
        settings.hasCompletedOnboarding = true
        self.browserController = BrowserController(settings: settings, deferInitialTab: false)
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        browserController.ensureInitialTabIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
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

    public func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where ThemeArchive.isSupportedArchive(url) {
            do {
                let installed = try browserController.themeManager.installArchive(at: url)
                browserController.selectTheme(id: installed.id)
            } catch {
                LunarLogger.theme.error("Failed to install theme \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }
}
