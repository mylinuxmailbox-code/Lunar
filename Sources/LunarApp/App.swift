import BrowserCore
import SwiftUI
import UI

@main
struct LunarApp: App {
    @NSApplicationDelegateAdaptor(LunarAppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Lunar", id: "main") {
            LunarBrowserView(
                browserController: appDelegate.browserController,
                uiState: appDelegate.uiState
            )
            .frame(minWidth: 920, minHeight: 620)
            .onOpenURL { url in
                appDelegate.openExternalURL(url)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .handlesExternalEvents(matching: ["*"])
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Tab") {
                    _ = appDelegate.browserController.openNewTab()
                    appDelegate.uiState.requestAddressFocus()
                }
                .keyboardShortcut("t", modifiers: [.command])

                Button("New Stealth Tab") {
                    _ = appDelegate.browserController.openNewTab(isDisposable: true)
                    appDelegate.uiState.stealthPhrase = appDelegate.browserController.randomStealthPhrase()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Close Tab") {
                    if let id = appDelegate.browserController.tabManager.activeTabID {
                        appDelegate.browserController.closeTab(id: id)
                    }
                }
                .keyboardShortcut("w", modifiers: [.command])
            }

            CommandMenu("Navigation") {
                Button("Open Location…") {
                    appDelegate.uiState.requestAddressFocus()
                }
                .keyboardShortcut("l", modifiers: [.command])

                Button("Reload Page") {
                    appDelegate.browserController.reload()
                }
                .keyboardShortcut("r", modifiers: [.command])

                Button("Back") {
                    appDelegate.browserController.goBack()
                }
                .keyboardShortcut("[", modifiers: [.command])

                Button("Forward") {
                    appDelegate.browserController.goForward()
                }
                .keyboardShortcut("]", modifiers: [.command])
            }

            CommandMenu("View") {
                Button("Toggle Sidebar") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        appDelegate.uiState.showSidebar.toggle()
                    }
                }
                .keyboardShortcut("s", modifiers: [.command])

                Button("Command Palette") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        appDelegate.uiState.showCommandPalette.toggle()
                        if appDelegate.uiState.showCommandPalette { appDelegate.uiState.showSettings = false }
                    }
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Toggle Focus Mode") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        appDelegate.uiState.isFocusMode.toggle()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button("Downloads") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        appDelegate.uiState.showDownloads.toggle()
                    }
                }
                .keyboardShortcut("j", modifiers: [.command])

                Button("Settings…") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        appDelegate.uiState.showSettings.toggle()
                        if appDelegate.uiState.showSettings { appDelegate.uiState.showCommandPalette = false }
                    }
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}
