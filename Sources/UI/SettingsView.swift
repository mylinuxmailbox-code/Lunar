import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

/// Clean native macOS 26+ Liquid Glass Settings panel (zero AI features).
/// Includes General, Privacy, Modes, Metal & Video, and Appearance.
public struct LunarSettingsView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var uiState: LunarUIState

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.uiState = uiState
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary)
                Spacer()
                ChromeIconButton(systemName: "xmark", helpText: "Close Settings (Esc)") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showSettings = false
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // General
                    settingsSection("General") {
                        settingsRow("Search Engine") {
                            Picker("", selection: Binding(
                                get: { browserController.settings.searchEngine },
                                set: {
                                    var updated = browserController.settings
                                    updated.setSearchEngine($0)
                                    browserController.settings = updated
                                }
                            )) {
                                ForEach(SearchEngine.allCases, id: \.self) { engine in
                                    Text(engine.rawValue).tag(engine)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                    }

                    // Modes & Memory
                    settingsSection("Modes & Memory") {
                        settingsRow("Operating Mode") {
                            Picker("", selection: Binding(
                                get: { browserController.settings.operatingMode },
                                set: { browserController.applyOperatingMode($0) }
                            )) {
                                ForEach(OperatingMode.allCases, id: \.self) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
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
                            Button("Hibernate Inactive") {
                                let count = browserController.optimizeMemoryNow()
                                uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Already optimal"
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.90))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.primary.opacity(0.10)))
                        }
                    }

                    // Privacy & Network
                    settingsSection("Privacy & Network") {
                        Toggle("Strip tracking parameters (utm_*, fbclid, gclid)", isOn: $browserController.settings.stripTrackingParameters)
                            .font(.system(size: 12.5))
                        Toggle("Prefetching", isOn: $browserController.settings.prefetchEnabled)
                            .font(.system(size: 12.5))
                        Toggle("Low-bandwidth mode", isOn: $browserController.settings.lowBandwidthMode)
                            .font(.system(size: 12.5))
                    }

                    // Metal & Video
                    settingsSection("Metal & Video") {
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

                    // Appearance
                    settingsSection("Appearance") {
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
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .frame(maxHeight: 460)
        }
        .frame(width: 520)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(Color.primary.opacity(0.45))
            content()
        }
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
}
