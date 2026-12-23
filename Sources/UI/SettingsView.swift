import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

public enum LunarSettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general = "General"
    case privacy = "Privacy"
    case modes = "Modes"
    case media = "Metal"
    case actions = "Actions"
    case appearance = "Look"
    public var id: String { rawValue }
}

/// Clean native macOS 26+ Liquid Glass Settings panel (zero AI features).
public struct LunarSettingsView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var uiState: LunarUIState

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.uiState = uiState
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Settings")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                ChromeIconButton(systemName: "xmark", helpText: "Close Settings") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showSettings = false
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            // Tab selector pills
            HStack(spacing: 4) {
                ForEach(LunarSettingsTab.allCases) { tab in
                    let selected = uiState.settingsTab == tab
                    Button {
                        uiState.settingsTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                            .foregroundStyle(Color.primary.opacity(selected ? 0.95 : 0.55))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Group {
                                    if selected {
                                        Capsule().fill(Color.primary.opacity(0.10))
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    switch uiState.settingsTab {
                    case .general: generalTab
                    case .privacy: privacyTab
                    case .modes: modesTab
                    case .media: mediaTab
                    case .actions: actionsTab
                    case .appearance: appearanceTab
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .frame(maxHeight: 420)
        }
        .frame(width: 540)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Search Engine") {
                Picker("", selection: Binding(
                    get: { browserController.settings.searchEngine },
                    set: {
                        var updated = browserController.settings
                        updated.setSearchEngine($0)
                        browserController.settings = updated
                    }
                )) {
                    ForEach(SearchEngine.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            Toggle("Prefetching", isOn: $browserController.settings.prefetchEnabled)
                .font(.system(size: 12.5))
            Toggle("Low-bandwidth mode", isOn: $browserController.settings.lowBandwidthMode)
                .font(.system(size: 12.5))
            pillButton("Run Onboarding Again") {
                uiState.showSettings = false
                uiState.onboardingState.step = 0
                uiState.showOnboarding = true
            }
            .padding(.top, 4)
        }
    }

    private var privacyTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Privacy Shield")
            Toggle("Strip tracking parameters (utm_*, fbclid, gclid)", isOn: $browserController.settings.stripTrackingParameters)
                .font(.system(size: 12.5))

            settingsRow("Content Blocker") {
                Text(browserController.contentBlocker.isRuleListLoaded
                     ? (browserController.contentBlocker.didLoadFromCache ? "Cached" : "Active")
                     : "Loading")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.60))
            }

            HStack(spacing: 8) {
                pillButton("Clear Cookies") {
                    browserController.clearCookiesOnly {
                        uiState.privacyStatusMessage = "Cookies cleared for current workspace."
                    }
                }
                pillButton("Clear All Site Data") {
                    browserController.clearCookiesAndSiteData {
                        uiState.privacyStatusMessage = "All site data cleared."
                    }
                }
                pillButton("New Stealth Tab") {
                    _ = browserController.openNewTab(isDisposable: true)
                    uiState.stealthPhrase = browserController.randomStealthPhrase()
                    uiState.showSettings = false
                }
            }

            if !uiState.privacyStatusMessage.isEmpty {
                Text(uiState.privacyStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.55))
            }

            sectionHeader("Optional Integrations")
            integrationRow(status: OptionalIntegrations.uBlockOriginLiteStatus())
            integrationRow(status: OptionalIntegrations.protonVPNStatus())
            integrationRow(status: OptionalIntegrations.bitwardenStatus())
        }
    }

    private var modesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Operating Mode") {
                Picker("", selection: Binding(
                    get: { browserController.settings.operatingMode },
                    set: { browserController.applyOperatingMode($0) }
                )) {
                    ForEach(OperatingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }

            HStack {
                Text("\(browserController.residentWebViewCount) resident · \(browserController.tabManager.hibernatedCount) hibernated")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.55))
                Spacer()
                pillButton("Hibernate Inactive") {
                    let count = browserController.optimizeMemoryNow()
                    uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Already optimal"
                }
            }

            Toggle("Focus Mode (hide chrome)", isOn: $uiState.isFocusMode)
                .font(.system(size: 12.5))

            pillButton("Open Performance Center") {
                uiState.showSettings = false
                uiState.showPerformanceCenter = true
            }
        }
    }

    private var mediaTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("MetalFX spatial upscaling", isOn: $browserController.settings.isMetalFXEnabled)
                .font(.system(size: 12.5))
            settingsRow("Scaling") {
                Picker("", selection: $browserController.settings.scalingMode) {
                    ForEach(ScalingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            settingsRow("Sharpening") {
                Picker("", selection: Binding(
                    get: { browserController.settings.sharpeningMode },
                    set: { mode in
                        browserController.settings.sharpeningMode = mode
                        browserController.settings.casIntensity = mode.defaultCASIntensity
                    }
                )) {
                    ForEach(SharpeningMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            settingsRow("Ultrawide") {
                Picker("", selection: $browserController.settings.ultrawideMode) {
                    ForEach(UltrawideMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
        }
    }

    private var actionsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(browserController.quickActionsStore.actions) { item in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { item.isEnabled },
                        set: { browserController.quickActionsStore.setEnabled($0, for: item.id) }
                    ))
                    .labelsHidden()
                    Image(systemName: item.iconName)
                        .font(.system(size: 12, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.primary.opacity(0.65))
                        .frame(width: 18)
                    Text(item.title)
                        .font(.system(size: 12.5))
                    Spacer()
                    Text(item.shortcut)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.45))
                }
            }
            pillButton("Reset Shortcuts to Defaults") {
                browserController.quickActionsStore.resetToDefaults()
            }
            .padding(.top, 4)
        }
    }

    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Mode") {
                Picker("", selection: Binding(
                    get: { browserController.settings.appearanceMode },
                    set: { browserController.setAppearanceMode($0) }
                )) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
            settingsRow("Theme") {
                Picker("", selection: Binding(
                    get: { browserController.themeManager.activeThemeID },
                    set: { browserController.selectTheme(id: $0) }
                )) {
                    ForEach(browserController.themeManager.themes) { theme in
                        Text(theme.manifest.name).tag(theme.id)
                    }
                }
                .labelsHidden()
                .frame(width: 170)
            }
        }
    }

    private func integrationRow(status: OptionalIntegrationStatus) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(status.name)
                    .font(.system(size: 12.5, weight: .medium))
                if status.isInstalled {
                    Text("Installed")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.50))
                }
                Spacer()
                pillButton(status.isInstalled ? "Open" : status.downloadLabel) {
                    OptionalIntegrations.openOrDownload(status)
                }
            }
            Text(status.limitationNote)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.primary.opacity(0.45))
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(Color.primary.opacity(0.45))
    }

    private func settingsRow<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.90))
            Spacer()
            control()
        }
    }

    private func pillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.primary.opacity(0.90))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(0.10)))
    }
}
