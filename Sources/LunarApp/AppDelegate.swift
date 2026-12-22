import AIEngine
import AppKit
import BrowserCore
import BrowserUI
import MetalEngine
import Shared
import ThemeEngine

@MainActor
public final class LunarAppDelegate: NSObject, NSApplicationDelegate {
    public let browserController = BrowserController(deferInitialTab: true)
    public lazy var metalRenderer = MetalRenderer()
    public let windowManager = WindowManager()
    public lazy var windowState = BrowserWindowState(settings: browserController.settings)
    public lazy var browserAgent = BrowserAgent(browserController: browserController)

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        windowState.onRequestOnboarding = { [weak self] in
            self?.showOnboarding()
        }
        if browserController.settings.hasCompletedOnboarding {
            openBrowserAfterReady()
        } else {
            showOnboarding()
        }
    }

    public func showOnboarding() {
        windowManager.presentOnboardingWindow(
            controller: browserController,
            uiState: windowState,
            onComplete: { [weak self] result in
                guard let self else { return }
                self.browserController.settings.stripTrackingParameters = result.stripTrackingParams
                self.browserController.applyOperatingMode(result.operatingMode)
                self.browserController.completeOnboarding(
                    tabLayout: result.tabLayout,
                    verticalSide: result.verticalSide,
                    searchEngine: result.searchEngine,
                    aiPersonality: result.aiPersonality,
                    themeID: result.themeID,
                    appearanceMode: result.appearanceMode
                )
                self.browserAgent.setPersonality(result.aiPersonality)
                self.windowManager.closeOnboardingWindow()
                self.openBrowserAfterReady()
            },
            onSkip: { [weak self] in
                guard let self else { return }
                let s = self.browserController.settings
                self.browserController.completeOnboarding(
                    tabLayout: s.tabLayout,
                    verticalSide: s.verticalTabSide,
                    searchEngine: s.searchEngine,
                    aiPersonality: s.aiPersonality,
                    themeID: s.activeThemeID,
                    appearanceMode: s.appearanceMode
                )
                self.windowManager.closeOnboardingWindow()
                self.openBrowserAfterReady()
            }
        )
    }

    public func openBrowserAfterReady() {
        browserController.ensureInitialTabIfNeeded()
        windowManager.presentMainWindow(
            controller: browserController,
            agent: browserAgent,
            uiState: windowState,
            renderer: metalRenderer
        )
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if browserController.settings.hasCompletedOnboarding {
                openBrowserAfterReady()
            } else {
                showOnboarding()
            }
        } else {
            windowManager.activateMainWindow()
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
