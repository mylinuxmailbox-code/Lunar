import AIEngine
import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general = "General"
    case tabs = "Tabs & Layout"
    case appearance = "Appearance"
    case privacy = "Privacy & Network"
    case ai = "AI Assistant"
    case performance = "Performance"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .general: return "gearshape"
        case .tabs: return "sidebar.left"
        case .appearance: return "paintpalette"
        case .privacy: return "lock.shield"
        case .ai: return "sparkles"
        case .performance: return "speedometer"
        }
    }
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var selectedSection: SettingsSection = .general
    public init() {}
}

public struct SettingsPanelView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var agent: BrowserAgent
    @ObservedObject var viewModel: SettingsViewModel
    let tokens: LunarThemeTokens
    let onRunOnboarding: () -> Void
    let onClose: () -> Void

    public init(
        browserController: BrowserController,
        agent: BrowserAgent,
        viewModel: SettingsViewModel,
        tokens: LunarThemeTokens,
        onRunOnboarding: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.browserController = browserController
        self.agent = agent
        self.viewModel = viewModel
        self.tokens = tokens
        self.onRunOnboarding = onRunOnboarding
        self.onClose = onClose
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Left section nav
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)

                ForEach(SettingsSection.allCases) { section in
                    let selected = viewModel.selectedSection == section
                    Button {
                        viewModel.selectedSection = section
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: section.icon)
                                .font(.system(size: 12))
                                .foregroundStyle(selected ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                                .frame(width: 18)
                            Text(section.rawValue)
                                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? tokens.primaryText.swiftUIColor : tokens.secondaryText.swiftUIColor)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                                .fill(selected ? tokens.tabActiveBackground.swiftUIColor : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(12)
            .frame(width: 176)
            .background(tokens.sidebarBackground.swiftUIColor)

            Rectangle()
                .fill(tokens.separator.swiftUIColor)
                .frame(width: 0.8)

            // Right detail content
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(viewModel.selectedSection.rawValue)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                    Spacer()
                    LunarIconButton(systemName: "xmark", tokens: tokens, helpText: "Close Settings", action: onClose)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch viewModel.selectedSection {
                        case .general:
                            settingRow("Search Engine") {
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
                                .frame(width: 180)
                            }
                            Button("Run Setup Onboarding Again…") {
                                onClose()
                                onRunOnboarding()
                            }
                            .controlSize(.small)

                        case .tabs:
                            settingRow("Tab Layout") {
                                Picker("", selection: $browserController.settings.tabLayout) {
                                    ForEach(TabLayoutMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 200)
                            }
                            if browserController.settings.tabLayout == .vertical {
                                settingRow("Sidebar Side") {
                                    Picker("", selection: $browserController.settings.verticalTabSide) {
                                        ForEach(VerticalTabSide.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                    }
                                    .pickerStyle(.segmented)
                                    .frame(width: 160)
                                }
                            }

                        case .appearance:
                            settingRow("Appearance") {
                                Picker("", selection: Binding(
                                    get: { browserController.settings.appearanceMode },
                                    set: { browserController.setAppearanceMode($0) }
                                )) {
                                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 220)
                            }
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(browserController.themeManager.themes) { theme in
                                    LunarThemePreviewCard(
                                        theme: theme,
                                        isSelected: browserController.themeManager.activeThemeID == theme.id
                                    ) {
                                        browserController.selectTheme(id: theme.id)
                                    }
                                }
                            }

                        case .privacy:
                            Toggle("Strip tracking parameters (utm_*, fbclid, gclid)", isOn: $browserController.settings.stripTrackingParameters)
                                .font(.system(size: 12.5))
                                .foregroundStyle(tokens.primaryText.swiftUIColor)
                            Toggle("Low-bandwidth mode", isOn: $browserController.settings.lowBandwidthMode)
                                .font(.system(size: 12.5))
                                .foregroundStyle(tokens.primaryText.swiftUIColor)
                            Toggle("Enable prefetching", isOn: $browserController.settings.prefetchEnabled)
                                .font(.system(size: 12.5))
                                .foregroundStyle(tokens.primaryText.swiftUIColor)

                        case .ai:
                            settingRow("Assistant Personality") {
                                Picker("", selection: Binding(
                                    get: { agent.personality },
                                    set: {
                                        agent.setPersonality($0)
                                        browserController.settings.aiPersonality = $0
                                    }
                                )) {
                                    ForEach(AIPersonality.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .frame(width: 170)
                            }
                            Text(agent.personality.summary)
                                .font(.system(size: 12))
                                .foregroundStyle(tokens.secondaryText.swiftUIColor)

                        case .performance:
                            settingRow("Operating Mode") {
                                Picker("", selection: Binding(
                                    get: { browserController.settings.operatingMode },
                                    set: { browserController.applyOperatingMode($0) }
                                )) {
                                    ForEach(OperatingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 240)
                            }
                            settingRow("Sharpening Mode") {
                                Picker("", selection: Binding(
                                    get: { browserController.settings.sharpeningMode },
                                    set: {
                                        browserController.settings.sharpeningMode = $0
                                        browserController.settings.casIntensity = $0.defaultCASIntensity
                                    }
                                )) {
                                    ForEach(SharpeningMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .frame(width: 160)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tokens.elevatedSurface.swiftUIColor)
        }
        .frame(width: 660, height: 440)
        .clipShape(RoundedRectangle(cornerRadius: LunarDesign.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.xl, style: .continuous)
                .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(tokens.isDark ? 0.50 : 0.18), radius: 24, y: 12)
    }

    private func settingRow<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(tokens.primaryText.swiftUIColor)
            Spacer()
            control()
        }
    }
}
