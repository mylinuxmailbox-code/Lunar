import AIEngine
import AppKit
import BrowserCore
import MetalEngine
import Shared
import SwiftUI
import ThemeEngine
import WebKit

private struct LunarWebViewContainer: NSViewRepresentable {
    let webView: WKWebView?

    func makeNSView(context: Context) -> NSView {
        let host = NSView(frame: .zero)
        if let webView {
            embed(webView, in: host)
        }
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if nsView.subviews.first !== webView {
            nsView.subviews.forEach { $0.removeFromSuperview() }
            if let webView {
                embed(webView, in: nsView)
            }
        }
    }

    private func embed(_ wv: WKWebView, in host: NSView) {
        wv.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            wv.topAnchor.constraint(equalTo: host.topAnchor),
            wv.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
    }
}

@MainActor
public final class BrowserWindowState: ObservableObject {
    @Published public var showAgentSidebar = false
    @Published public var showPerformanceHUD = false
    @Published public var showThemeSwitcher = false
    @Published public var showDownloads = false
    @Published public var showSettings = false
    @Published public var showFindBar = false
    @Published public var findQuery = ""
    public let hudViewModel = PerformanceHUDViewModel()
    public let themeViewModel = ThemeSwitcherViewModel()
    public let newTabViewModel = NewTabPageViewModel()
    public let settingsViewModel = SettingsViewModel()
    public let downloadsStore = DownloadsStore()
    public let onboardingViewModel: OnboardingViewModel
    public var onRequestOnboarding: (() -> Void)?

    public init(settings: AppSettings = .default) {
        self.onboardingViewModel = OnboardingViewModel(settings: settings)
    }
}

public struct BrowserWindowView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var agent: BrowserAgent
    @ObservedObject var uiState: BrowserWindowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let renderer: MetalRenderer

    public init(browserController: BrowserController, agent: BrowserAgent, uiState: BrowserWindowState, renderer: MetalRenderer) {
        self.browserController = browserController
        self.agent = agent
        self.uiState = uiState
        self.renderer = renderer
    }

    private var tokens: LunarThemeTokens {
        browserController.activeTokens
    }

    private var motion: Animation? {
        LunarAnimationEngine.transition(
            reduceMotion: reduceMotion,
            operatingMode: browserController.settings.operatingMode
        )
    }

    private var isShowingNewTabPage: Bool {
        guard let urlStr = browserController.tabManager.activeTab?.urlString else { return true }
        return urlStr == "about:newtab" || urlStr == "about:blank" || urlStr.isEmpty
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if browserController.settings.tabLayout == .vertical && browserController.settings.verticalTabSide == .left {
                    verticalSidebar(isLeftSide: true)
                }

                VStack(spacing: 0) {
                    NavigationToolbarView(
                        browserController: browserController,
                        showAgentSidebar: $uiState.showAgentSidebar,
                        showPerformanceHUD: $uiState.showPerformanceHUD,
                        showThemeSwitcher: $uiState.showThemeSwitcher,
                        showDownloads: $uiState.showDownloads,
                        showSettings: $uiState.showSettings,
                        tokens: tokens,
                        needsTrafficLightInset: browserController.settings.tabLayout == .horizontal || browserController.settings.verticalTabSide == .right
                    )

                    if browserController.settings.tabLayout == .horizontal {
                        TabBarView(
                            tabManager: browserController.tabManager,
                            tokens: tokens,
                            onSelect: { browserController.selectTab(id: $0) },
                            onClose: { browserController.closeTab(id: $0) },
                            onDuplicate: { _ = browserController.duplicateTab(id: $0) },
                            onNewTab: { _ = browserController.openNewTab() }
                        )
                    }

                    if uiState.showFindBar {
                        HStack(spacing: LunarDesign.Spacing.sm) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11))
                                .foregroundStyle(tokens.mutedText.swiftUIColor)
                            TextField("Find in page…", text: $uiState.findQuery)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundStyle(tokens.primaryText.swiftUIColor)
                                .onSubmit { browserController.findInPage(uiState.findQuery) }
                            Button("Find") { browserController.findInPage(uiState.findQuery) }
                                .controlSize(.small)
                            Button("Done") { uiState.showFindBar = false }
                                .controlSize(.small)
                        }
                        .padding(.horizontal, LunarDesign.Spacing.md)
                        .padding(.vertical, 7)
                        .background(tokens.elevatedSurface.swiftUIColor)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(tokens.separator.swiftUIColor).frame(height: 0.8)
                        }
                    }

                    // Inset framed viewport with native Lunar New Tab Page for about:newtab
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                            .fill(tokens.contentViewportBackground.swiftUIColor)
                            .overlay {
                                Group {
                                    if isShowingNewTabPage {
                                        NewTabPageView(
                                            browserController: browserController,
                                            viewModel: uiState.newTabViewModel,
                                            tokens: tokens
                                        )
                                    } else {
                                        LunarWebViewContainer(webView: browserController.activeWebView)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous))
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                    .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8)
                            )
                            .padding(LunarDesign.Size.viewportInset)

                        if uiState.showPerformanceHUD {
                            PerformanceHUDView(
                                browserController: browserController,
                                renderer: renderer,
                                viewModel: uiState.hudViewModel,
                                tokens: tokens
                            )
                            .padding(LunarDesign.Spacing.md)
                        } else if uiState.showThemeSwitcher {
                            ThemeSwitcherView(
                                browserController: browserController,
                                themeManager: browserController.themeManager,
                                viewModel: uiState.themeViewModel,
                                tokens: tokens
                            ) {
                                browserController.applyThemeToAllTabs()
                            }
                            .padding(LunarDesign.Spacing.md)
                        } else if uiState.showDownloads {
                            DownloadsPopoverView(store: uiState.downloadsStore, tokens: tokens)
                                .padding(LunarDesign.Spacing.md)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if browserController.settings.tabLayout == .vertical && browserController.settings.verticalTabSide == .right {
                    verticalSidebar(isLeftSide: false)
                }

                if uiState.showAgentSidebar {
                    Rectangle().fill(tokens.separator.swiftUIColor).frame(width: 0.8)
                    AgentSidebarView(agent: agent, tokens: tokens)
                }
            }

            if uiState.showSettings {
                Color.black.opacity(tokens.isDark ? 0.50 : 0.25)
                    .ignoresSafeArea()
                    .onTapGesture { uiState.showSettings = false }
                SettingsPanelView(
                    browserController: browserController,
                    agent: agent,
                    viewModel: uiState.settingsViewModel,
                    tokens: tokens,
                    onRunOnboarding: { uiState.onRequestOnboarding?() },
                    onClose: { uiState.showSettings = false }
                )
            }
        }
        .background(tokens.windowBackground.swiftUIColor)
        .animation(motion, value: browserController.settings.isVerticalSidebarExpanded)
        .animation(motion, value: browserController.settings.tabLayout)
        .animation(motion, value: uiState.showAgentSidebar)
        .animation(motion, value: uiState.showThemeSwitcher)
        .animation(motion, value: uiState.showPerformanceHUD)
        .animation(motion, value: uiState.showDownloads)
        .animation(motion, value: uiState.showSettings)
        .preferredColorScheme(tokens.isDark ? .dark : .light)
    }

    private func verticalSidebar(isLeftSide: Bool) -> some View {
        VerticalTabSidebarView(
            browserController: browserController,
            tabManager: browserController.tabManager,
            tokens: tokens,
            isExpanded: browserController.settings.isVerticalSidebarExpanded,
            isLeftSide: isLeftSide,
            onToggleExpand: {
                withAnimation(motion) {
                    browserController.settings.isVerticalSidebarExpanded.toggle()
                }
            },
            onSelect: { browserController.selectTab(id: $0) },
            onClose: { browserController.closeTab(id: $0) },
            onDuplicate: { _ = browserController.duplicateTab(id: $0) },
            onNewTab: { _ = browserController.openNewTab() },
            onNewDisposableTab: { _ = browserController.openNewTab(isDisposable: true) }
        )
    }
}
