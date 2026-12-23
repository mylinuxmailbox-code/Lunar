import AppKit
import BrowserCore
import Shared
import UI

@MainActor
public final class LunarAppDelegate: NSObject, NSApplicationDelegate {
    public let browserController: BrowserController
    public let uiState = LunarUIState()

    public override init() {
        var settings = SettingsStore.load()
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
}
