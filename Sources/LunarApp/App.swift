import BrowserCore
import BrowserUI
import Shared
import SwiftUI

@main
struct LunarApp: App {
    @NSApplicationDelegateAdaptor(LunarAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Tab") {
                    guard appDelegate.browserController.settings.hasCompletedOnboarding else { return }
                    _ = appDelegate.browserController.openNewTab()
                }
                .keyboardShortcut("t", modifiers: [.command])

                Button("New Disposable Tab") {
                    guard appDelegate.browserController.settings.hasCompletedOnboarding else { return }
                    _ = appDelegate.browserController.openNewTab(isDisposable: true)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Duplicate Active Tab") {
                    guard appDelegate.browserController.settings.hasCompletedOnboarding,
                          let id = appDelegate.browserController.tabManager.activeTabID else { return }
                    _ = appDelegate.browserController.duplicateTab(id: id)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("Close Tab") {
                    guard appDelegate.browserController.settings.hasCompletedOnboarding,
                          let id = appDelegate.browserController.tabManager.activeTabID else { return }
                    appDelegate.browserController.closeTab(id: id)
                }
                .keyboardShortcut("w", modifiers: [.command])
            }

            CommandMenu("Navigation") {
                Button("Reload Page") { appDelegate.browserController.reload() }
                    .keyboardShortcut("r", modifiers: [.command])
                Button("Back") { appDelegate.browserController.goBack() }
                    .keyboardShortcut("[", modifiers: [.command])
                Button("Forward") { appDelegate.browserController.goForward() }
                    .keyboardShortcut("]", modifiers: [.command])
                Divider()
                Button("Find in Page...") {
                    appDelegate.windowState.showFindBar = true
                }
                .keyboardShortcut("f", modifiers: [.command])
            }

            CommandMenu("View") {
                Button("Toggle Vertical / Horizontal Tabs") {
                    let current = appDelegate.browserController.settings.tabLayout
                    appDelegate.browserController.settings.tabLayout = (current == .vertical) ? .horizontal : .vertical
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button("Resource Intelligence Dashboard") {
                    appDelegate.windowState.showPerformanceHUD.toggle()
                    if appDelegate.windowState.showPerformanceHUD {
                        appDelegate.windowState.showThemeSwitcher = false
                    }
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Themes & Appearance") {
                    appDelegate.windowState.showThemeSwitcher.toggle()
                    if appDelegate.windowState.showThemeSwitcher {
                        appDelegate.windowState.showPerformanceHUD = false
                    }
                }

                Button("AI Assistant Sidebar") {
                    appDelegate.windowState.showAgentSidebar.toggle()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Button("Settings…") {
                    appDelegate.windowState.showSettings.toggle()
                }
                .keyboardShortcut(",", modifiers: [.command])

                Divider()
                Button("Run Setup Onboarding...") {
                    appDelegate.showOnboarding()
                }
            }
        }
    }
}
