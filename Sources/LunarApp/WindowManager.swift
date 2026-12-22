import AIEngine
import AppKit
import BrowserCore
import BrowserUI
import MetalEngine
import Shared
import SwiftUI

/// Manages dedicated full-screen Onboarding window and main Lunar browser window lifecycle.
/// Guarantees NO browser window or tab is created until onboarding completes or is skipped.
@MainActor
public final class WindowManager: NSObject, NSWindowDelegate {
    public private(set) var onboardingWindow: NSWindow?
    public private(set) var mainWindow: NSWindow?

    public override init() {
        super.init()
    }

    public func presentOnboardingWindow(
        controller: BrowserController,
        uiState: BrowserWindowState,
        onComplete: @escaping (OnboardingResult) -> Void,
        onSkip: @escaping () -> Void
    ) {
        if let existing = onboardingWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        uiState.onboardingViewModel.reset(from: controller.settings)

        let view = OnboardingView(
            viewModel: uiState.onboardingViewModel,
            themeManager: controller.themeManager,
            onFinish: { result in onComplete(result) },
            onSkip: { onSkip() }
        )

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let window = NSWindow(
            contentRect: screenFrame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to Lunar"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 960, height: 640)
        window.setFrame(screenFrame, display: true)
        window.contentViewController = NSHostingController(rootView: view)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.onboardingWindow = window
    }

    public func closeOnboardingWindow() {
        onboardingWindow?.orderOut(nil)
        onboardingWindow?.close()
        onboardingWindow = nil
    }

    public func presentMainWindow(
        controller: BrowserController,
        agent: BrowserAgent,
        uiState: BrowserWindowState,
        renderer: MetalRenderer
    ) {
        if let existing = mainWindow {
            if existing.isMiniaturized { existing.deminiaturize(nil) }
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = BrowserWindowView(
            browserController: controller,
            agent: agent,
            uiState: uiState,
            renderer: renderer
        )

        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(max(visible.width * 0.88, 1080), 1560)
        let height = min(max(visible.height * 0.88, 700), 980)
        let rect = NSRect(
            x: visible.midX - width / 2,
            y: visible.midY - height / 2,
            width: width,
            height: height
        )

        let window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Lunar"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 920, height: 620)
        window.contentViewController = NSHostingController(rootView: view)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.mainWindow = window
    }

    public func activateMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let win = mainWindow ?? onboardingWindow {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
        }
    }

    public func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSWindow else { return }
        if closed === onboardingWindow {
            onboardingWindow = nil
        }
    }
}
