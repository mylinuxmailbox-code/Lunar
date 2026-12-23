import BrowserCore
import SwiftUI

/// Observable UI state for Lunar's native Liquid Glass browser shell.
/// Avoids `@State` so builds succeed under both Xcode and Swift Command Line Tools.
@MainActor
public final class LunarUIState: ObservableObject {
    @Published public var showSidebar: Bool = false
    @Published public var showCommandPalette: Bool = false
    @Published public var commandQuery: String = ""
    @Published public var focusAddressToken: Int = 0

    public init() {}

    public func requestAddressFocus() {
        focusAddressToken += 1
    }
}

/// Root macOS 26+ Liquid Glass browser view.
/// Webpage renders 100% edge-to-edge behind a single floating `GlassEffectContainer` top bar.
public struct LunarBrowserView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var uiState: LunarUIState
    @FocusState private var isAddressFocused: Bool
    @Namespace private var glassNamespace

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.uiState = uiState
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // 100% edge-to-edge webpage canvas
            WebKitCanvas(webView: browserController.activeWebView)
                .ignoresSafeArea()

            // Floating Liquid Glass top bar (single GlassEffectContainer, 3 capsules)
            FloatingTopBar(
                browserController: browserController,
                uiState: uiState,
                isAddressFocused: $isAddressFocused,
                namespace: glassNamespace
            )
            .ignoresSafeArea(edges: .top)

            // Floating 230pt Liquid Glass sidebar when toggled
            if uiState.showSidebar {
                HStack {
                    FloatingTabSidebar(
                        browserController: browserController,
                        tabManager: browserController.tabManager,
                        namespace: glassNamespace
                    )
                    .padding(.leading, 12)
                    .padding(.top, 54)
                    .padding(.bottom, 12)
                    Spacer()
                }
                .ignoresSafeArea()
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            // Minimal Command Palette / Tab Overview when toggled
            if uiState.showCommandPalette {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture {
                        uiState.showCommandPalette = false
                    }
                commandPalette
                    .padding(.top, 54)
                    .ignoresSafeArea(edges: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showSidebar)
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: uiState.showCommandPalette)
        .onChange(of: uiState.focusAddressToken) { _, _ in
            isAddressFocused = true
        }
    }

    private var commandPalette: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.primary.opacity(0.60))
                TextField("Jump to tab or enter URL", text: $uiState.commandQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        let q = uiState.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        uiState.commandQuery = ""
                        uiState.showCommandPalette = false
                        if !q.isEmpty {
                            browserController.navigate(to: q)
                        }
                    }
                ChromeIconButton(systemName: "xmark", helpText: "Close") {
                    uiState.showCommandPalette = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            VStack(spacing: 2) {
                ForEach(filteredTabs) { tab in
                    HStack(spacing: 8) {
                        Image(systemName: "globe")
                            .font(.system(size: 12.5, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.60))
                        Text(tab.title.isEmpty ? "New Tab" : tab.title)
                            .font(.system(size: 12.5))
                            .lineLimit(1)
                        Spacer()
                        Text(cleanHost(tab.urlString))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(
                        Group {
                            if tab.id == browserController.tabManager.activeTabID {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.10))
                            }
                        }
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        browserController.selectTab(id: tab.id)
                        uiState.showCommandPalette = false
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 10)
        }
        .frame(width: 480)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var filteredTabs: [BrowserTab] {
        let q = uiState.commandQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return browserController.tabManager.tabs }
        return browserController.tabManager.tabs.filter {
            $0.title.lowercased().contains(q) || $0.urlString.lowercased().contains(q)
        }
    }

    private func cleanHost(_ raw: String) -> String {
        URL(string: raw)?.host ?? raw
    }
}
