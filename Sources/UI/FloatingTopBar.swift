import BrowserCore
import SwiftUI

/// Single floating Liquid Glass navigation layer anchored over the top edge of the WebKit canvas.
/// Contains three tightly scoped 36pt capsules inside ONE `GlassEffectContainer(spacing: 10)`.
/// Zero glass-on-glass nesting, zero colored glows, zero fake borders.
public struct FloatingTopBar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var uiState: LunarUIState
    @FocusState.Binding var isAddressFocused: Bool
    let namespace: Namespace.ID

    public init(
        browserController: BrowserController,
        uiState: LunarUIState,
        isAddressFocused: FocusState<Bool>.Binding,
        namespace: Namespace.ID
    ) {
        self.browserController = browserController
        self.uiState = uiState
        self._isAddressFocused = isAddressFocused
        self.namespace = namespace
    }

    private var activeTab: BrowserTab? {
        browserController.tabManager.activeTab
    }

    private var isSecure: Bool {
        browserController.omniboxText.lowercased().hasPrefix("https://")
    }

    private var isLoading: Bool {
        activeTab?.isLoading ?? false
    }

    private var displayDomain: String {
        let raw = browserController.omniboxText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw), let host = url.host, !host.isEmpty else {
            return raw.isEmpty ? "Search or enter website" : raw
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    public var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                // Left Capsule: Sidebar toggle, hairline divider, Back, Forward
                HStack(spacing: 2) {
                    ChromeIconButton(
                        systemName: "sidebar.left",
                        isActive: uiState.showSidebar,
                        helpText: "Toggle Sidebar (⌘S)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.showSidebar.toggle()
                        }
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 0.5, height: 14)
                        .padding(.horizontal, 2)

                    ChromeIconButton(
                        systemName: "chevron.left",
                        isDisabled: !browserController.canGoBack,
                        helpText: "Back (⌘[)"
                    ) {
                        browserController.goBack()
                    }

                    ChromeIconButton(
                        systemName: "chevron.right",
                        isDisabled: !browserController.canGoForward,
                        helpText: "Forward (⌘])"
                    ) {
                        browserController.goForward()
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 36)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("lunar-capsule-nav", in: namespace)

                Spacer(minLength: 8)

                // Center Capsule: Address & Search bar + hairline loading indicator underneath
                VStack(spacing: 2) {
                    HStack(spacing: 8) {
                        Image(systemName: isSecure ? "lock.fill" : "globe")
                            .font(.system(size: 12.5, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.62))

                        ZStack(alignment: .center) {
                            if isAddressFocused {
                                TextField("Search or enter website", text: $browserController.omniboxText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.primary)
                                    .focused($isAddressFocused)
                                    .onSubmit {
                                        let target = browserController.omniboxText
                                        isAddressFocused = false
                                        browserController.navigate(to: target)
                                    }
                            } else {
                                Text(displayDomain)
                                    .font(.system(size: 13))
                                    .foregroundStyle(
                                        browserController.omniboxText.isEmpty
                                            ? Color.primary.opacity(0.45)
                                            : Color.primary.opacity(0.92)
                                    )
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        isAddressFocused = true
                                    }
                            }
                        }

                        ChromeIconButton(
                            systemName: isLoading ? "xmark" : "arrow.clockwise",
                            helpText: isLoading ? "Stop Loading" : "Reload (⌘R)"
                        ) {
                            if isLoading {
                                browserController.stopLoading()
                            } else {
                                browserController.reload()
                            }
                        }
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .frame(maxWidth: 520)
                    .frame(height: 36)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("lunar-capsule-omnibox", in: namespace)

                    if isLoading {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .scaleEffect(x: 1.0, y: 0.45, anchor: .center)
                            .frame(maxWidth: 460, maxHeight: 2)
                            .transition(.opacity)
                    }
                }

                Spacer(minLength: 8)

                // Right Capsule: New Tab & Tab Overview / Command Palette
                HStack(spacing: 2) {
                    ChromeIconButton(
                        systemName: "plus",
                        helpText: "New Tab (⌘T)"
                    ) {
                        _ = browserController.openNewTab()
                        isAddressFocused = true
                    }

                    ChromeIconButton(
                        systemName: "command",
                        isActive: uiState.showCommandPalette,
                        helpText: "Command Palette (⌘K)"
                    ) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            uiState.showCommandPalette.toggle()
                        }
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 36)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("lunar-capsule-actions", in: namespace)
            }
            .padding(.leading, 78) // Clearance for native macOS traffic lights
            .padding(.trailing, 12)
            .padding(.top, 10)
        }
    }
}
