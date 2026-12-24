import BrowserCore
import SwiftUI

/// Lightweight Liquid Glass panel for creating and managing custom website keyboard shortcuts (`⌥⌘<key>`).
public struct WebsiteShortcutsPopover: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var profileManager: LunarProfileManager
    @ObservedObject var uiState: LunarUIState

    public init(
        browserController: BrowserController,
        profileManager: LunarProfileManager,
        uiState: LunarUIState
    ) {
        self.browserController = browserController
        self.profileManager = profileManager
        self.uiState = uiState
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Website Shortcuts")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Text("Trigger with Option + Cmd + Key")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }

            VStack(spacing: 6) {
                TextField("Site name (e.g. YouTube)", text: $uiState.shortcutTitleDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))

                HStack(spacing: 6) {
                    TextField("https://example.com", text: $uiState.shortcutURLDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))

                    TextField("Key", text: $uiState.shortcutKeyDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .frame(width: 44)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.08)))
                        .onChange(of: uiState.shortcutKeyDraft) { _, newValue in
                            let filtered = String(newValue.filter { $0.isLetter || $0.isNumber }.prefix(1)).uppercased()
                            if uiState.shortcutKeyDraft != filtered {
                                uiState.shortcutKeyDraft = filtered
                            }
                        }
                }

                HStack(spacing: 6) {
                    let activeURL = browserController.omniboxText
                    if activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://") {
                        Button("Use Current Site") {
                            uiState.shortcutURLDraft = activeURL
                            uiState.shortcutTitleDraft = browserController.tabManager.activeTab?.title ?? (URL(string: activeURL)?.host ?? activeURL)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.80))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                    Spacer()
                    let valid = !uiState.shortcutURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && uiState.shortcutKeyDraft.count == 1
                    Button("Add Shortcut") {
                        let resolvedURL = uiState.shortcutURLDraft.contains("://")
                            ? uiState.shortcutURLDraft
                            : "https://\(uiState.shortcutURLDraft)"
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            if profileManager.addWebsiteShortcut(
                                title: uiState.shortcutTitleDraft,
                                urlString: resolvedURL,
                                key: uiState.shortcutKeyDraft
                            ) != nil {
                                uiState.shortcutTitleDraft = ""
                                uiState.shortcutURLDraft = ""
                                uiState.shortcutKeyDraft = ""
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.primary.opacity(0.12)))
                    .disabled(!valid)
                    .opacity(valid ? 1.0 : 0.45)
                }
            }
            .onAppear {
                let activeURL = browserController.omniboxText
                if uiState.shortcutURLDraft.isEmpty,
                   activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://") {
                    uiState.shortcutURLDraft = activeURL
                    uiState.shortcutTitleDraft = browserController.tabManager.activeTab?.title ?? (URL(string: activeURL)?.host ?? activeURL)
                }
            }

            if profileManager.websiteShortcuts.isEmpty {
                Text("No shortcuts yet. Assign a single letter or number key to jump straight to any site.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .padding(.vertical, 4)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(profileManager.websiteShortcuts) { shortcut in
                            HStack(spacing: 8) {
                                Text(shortcut.displayChord)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.primary.opacity(0.88))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.08)))
                                Button {
                                    _ = browserController.openNewTab(urlString: shortcut.urlString, isDisposable: false)
                                    uiState.showWebsiteShortcuts = false
                                } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(shortcut.title)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.primary.opacity(0.92))
                                            .lineLimit(1)
                                        Text(URL(string: shortcut.urlString)?.host ?? shortcut.urlString)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Color.primary.opacity(0.45))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                ChromeIconButton(systemName: "xmark", helpText: "Delete shortcut") {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                        profileManager.removeWebsiteShortcut(id: shortcut.id)
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                        }
                    }
                    .animation(.spring(response: 0.30, dampingFraction: 0.85), value: profileManager.websiteShortcuts)
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(14)
        .frame(width: 340)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
