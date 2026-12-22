import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

@MainActor
public final class OnboardingViewModel: ObservableObject {
    public static let totalSteps = 7

    @Published public var step: Int = 0
    @Published public var tabLayout: TabLayoutMode
    @Published public var verticalSide: VerticalTabSide
    @Published public var searchEngine: SearchEngine
    @Published public var aiPersonality: AIPersonality
    @Published public var selectedThemeID: String
    @Published public var appearanceMode: AppearanceMode
    @Published public var stripTrackingParams: Bool
    @Published public var operatingMode: OperatingMode

    public init(settings: AppSettings) {
        self.tabLayout = settings.tabLayout
        self.verticalSide = settings.verticalTabSide
        self.searchEngine = settings.searchEngine
        self.aiPersonality = settings.aiPersonality
        self.selectedThemeID = settings.activeThemeID
        self.appearanceMode = settings.appearanceMode
        self.stripTrackingParams = settings.stripTrackingParameters
        self.operatingMode = settings.operatingMode
    }

    public func reset(from settings: AppSettings) {
        step = 0
        tabLayout = settings.tabLayout
        verticalSide = settings.verticalTabSide
        searchEngine = settings.searchEngine
        aiPersonality = settings.aiPersonality
        selectedThemeID = settings.activeThemeID
        appearanceMode = settings.appearanceMode
        stripTrackingParams = settings.stripTrackingParameters
        operatingMode = settings.operatingMode
    }
}

public struct OnboardingResult: Sendable {
    public let tabLayout: TabLayoutMode
    public let verticalSide: VerticalTabSide
    public let searchEngine: SearchEngine
    public let aiPersonality: AIPersonality
    public let themeID: String
    public let appearanceMode: AppearanceMode
    public let stripTrackingParams: Bool
    public let operatingMode: OperatingMode
}

public struct OnboardingView: View {
    @ObservedObject var viewModel: OnboardingViewModel
    @ObservedObject var themeManager: ThemeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onFinish: (OnboardingResult) -> Void
    let onSkip: () -> Void

    public init(
        viewModel: OnboardingViewModel,
        themeManager: ThemeManager,
        onFinish: @escaping (OnboardingResult) -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.themeManager = themeManager
        self.onFinish = onFinish
        self.onSkip = onSkip
    }

    private var previewTheme: InstalledTheme {
        themeManager.themes.first(where: { $0.id == viewModel.selectedThemeID }) ?? ThemeManager.builtInThemes[0]
    }

    private var tokens: LunarThemeTokens {
        LunarThemeTokens.derive(from: previewTheme.manifest)
    }

    public var body: some View {
        ZStack {
            // Full-screen calm backdrop inspired by Helium's distraction-free setup canvas
            tokens.windowBackground.swiftUIColor
                .ignoresSafeArea()

            // Subtle ambient radial halo behind the center stage
            RadialGradient(
                colors: [
                    tokens.accentPrimary.swiftUIColor.opacity(tokens.isDark ? 0.14 : 0.08),
                    Color.clear
                ],
                center: .center,
                startRadius: 40,
                endRadius: 560
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top minimal header
                HStack {
                    HStack(spacing: 10) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tokens.accentPrimary.swiftUIColor)
                        Text("Lunar")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tokens.primaryText.swiftUIColor)
                    }
                    Spacer()
                    // Step indicator pills
                    HStack(spacing: 6) {
                        ForEach(0..<OnboardingViewModel.totalSteps, id: \.self) { index in
                            Capsule()
                                .fill(index == viewModel.step
                                      ? tokens.accentPrimary.swiftUIColor
                                      : (index < viewModel.step
                                         ? tokens.accentPrimary.swiftUIColor.opacity(0.45)
                                         : tokens.borderStrong.swiftUIColor))
                                .frame(width: index == viewModel.step ? 24 : 7, height: 6)
                        }
                    }
                    Spacer()
                    Button("Skip Setup", action: onSkip)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 40)
                .padding(.top, 28)
                .padding(.bottom, 16)

                Spacer(minLength: 16)

                // Main single-focus centered stage
                Group {
                    switch viewModel.step {
                    case 0: welcomeStep
                    case 1: layoutStep
                    case 2: searchStep
                    case 3: aiStep
                    case 4: themeStep
                    case 5: privacyPerformanceStep
                    default: confirmationStep
                    }
                }
                .frame(maxWidth: 740)
                .padding(.horizontal, 36)
                .padding(.vertical, 32)
                .background(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.xl, style: .continuous)
                        .fill(tokens.elevatedSurface.swiftUIColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.xl, style: .continuous)
                        .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 1)
                )
                .animation(LunarAnimationEngine.onboarding(reduceMotion: reduceMotion), value: viewModel.step)

                Spacer(minLength: 16)

                // Bottom navigation bar
                HStack {
                    Button(action: {
                        withAnimation(LunarAnimationEngine.onboarding(reduceMotion: reduceMotion)) {
                            viewModel.step = max(0, viewModel.step - 1)
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Back")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .fill(tokens.hoverFill.swiftUIColor)
                        )
                    }
                    .buttonStyle(.plain)
                    .opacity(viewModel.step == 0 ? 0 : 1)
                    .disabled(viewModel.step == 0)

                    Spacer()

                    Text("Step \(viewModel.step + 1) of \(OnboardingViewModel.totalSteps)")
                        .font(.system(size: 12))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)

                    Spacer()

                    if viewModel.step < OnboardingViewModel.totalSteps - 1 {
                        Button(action: {
                            withAnimation(LunarDesign.Motion.onboarding(reduceMotion: reduceMotion)) {
                                viewModel.step = min(OnboardingViewModel.totalSteps - 1, viewModel.step + 1)
                            }
                        }) {
                            HStack(spacing: 6) {
                                Text(viewModel.step == 0 ? "Get Started" : "Continue")
                                    .font(.system(size: 13, weight: .semibold))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                    .fill(tokens.accentPrimary.swiftUIColor)
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button(action: finish) {
                            HStack(spacing: 6) {
                                Text("Launch Lunar")
                                    .font(.system(size: 13, weight: .semibold))
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                    .fill(tokens.accentPrimary.swiftUIColor)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 28)
            }
        }
        .frame(minWidth: 960, minHeight: 640)
    }

    private func finish() {
        onFinish(OnboardingResult(
            tabLayout: viewModel.tabLayout,
            verticalSide: viewModel.verticalSide,
            searchEngine: viewModel.searchEngine,
            aiPersonality: viewModel.aiPersonality,
            themeID: viewModel.selectedThemeID,
            appearanceMode: viewModel.appearanceMode,
            stripTrackingParams: viewModel.stripTrackingParams,
            operatingMode: viewModel.operatingMode
        ))
    }

    // MARK: - Step Views

    private var welcomeStep: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(tokens.accentSoftFill.swiftUIColor)
                    .frame(width: 84, height: 84)
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(tokens.accentPrimary.swiftUIColor)
            }
            Text("Welcome to Lunar")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(tokens.primaryText.swiftUIColor)
            Text("A quiet, native Apple Silicon browser designed around clarity, memory intelligence, and on-device privacy.")
                .font(.system(size: 15))
                .foregroundStyle(tokens.secondaryText.swiftUIColor)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 500)

            HStack(spacing: 24) {
                featurePill(icon: "cpu", title: "Native Swift & Metal")
                featurePill(icon: "lock.shield", title: "Private by Default")
                featurePill(icon: "memorychip", title: "Smart Tab Hibernation")
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func featurePill(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tokens.accentPrimary.swiftUIColor)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tokens.secondaryText.swiftUIColor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(tokens.urlBarBackground.swiftUIColor)
        )
        .overlay(
            Capsule().strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8)
        )
    }

    private var layoutStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(title: "Choose your tab layout", subtitle: "Both layouts are first-class designs. You can switch anytime with Cmd+Shift+L.")
            HStack(spacing: 16) {
                layoutCard(
                    mode: .vertical,
                    title: "Vertical Sidebar",
                    subtitle: "Workspaces, pinned icons, and spacious reading room like Zen."
                )
                layoutCard(
                    mode: .horizontal,
                    title: "Horizontal Strip",
                    subtitle: "Classic top tab bar with compact unified navigation chrome."
                )
            }
            if viewModel.tabLayout == .vertical {
                HStack(spacing: 12) {
                    Text("Sidebar position")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    Picker("", selection: $viewModel.verticalSide) {
                        ForEach(VerticalTabSide.allCases, id: \.self) { side in
                            Text(side.rawValue).tag(side)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                }
            }
        }
    }

    private func layoutCard(mode: TabLayoutMode, title: String, subtitle: String) -> some View {
        let selected = viewModel.tabLayout == mode
        return Button {
            viewModel.tabLayout = mode
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                // Wireframe preview
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(tokens.windowBackground.swiftUIColor)
                    if mode == .vertical {
                        HStack(spacing: 6) {
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 2).fill(tokens.accentSoftFill.swiftUIColor).frame(height: 10)
                                RoundedRectangle(cornerRadius: 2).fill(tokens.hoverFill.swiftUIColor).frame(height: 8)
                                RoundedRectangle(cornerRadius: 2).fill(tokens.hoverFill.swiftUIColor).frame(height: 8)
                                Spacer()
                            }
                            .frame(width: 48)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(tokens.sidebarBackground.swiftUIColor))
                            RoundedRectangle(cornerRadius: 6)
                                .fill(tokens.contentViewportBackground.swiftUIColor)
                        }
                        .padding(8)
                    } else {
                        VStack(spacing: 6) {
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 2).fill(tokens.accentSoftFill.swiftUIColor).frame(width: 58, height: 10)
                                RoundedRectangle(cornerRadius: 2).fill(tokens.hoverFill.swiftUIColor).frame(width: 58, height: 10)
                                RoundedRectangle(cornerRadius: 2).fill(tokens.hoverFill.swiftUIColor).frame(width: 42, height: 10)
                                Spacer()
                            }
                            RoundedRectangle(cornerRadius: 6)
                                .fill(tokens.contentViewportBackground.swiftUIColor)
                        }
                        .padding(8)
                    }
                }
                .frame(height: 104)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8)
                )

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tokens.primaryText.swiftUIColor)
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    }
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                    .fill(selected ? tokens.accentSoftFill.swiftUIColor.opacity(0.45) : tokens.urlBarBackground.swiftUIColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                    .strokeBorder(selected ? tokens.accentPrimary.swiftUIColor : tokens.borderSubtle.swiftUIColor, lineWidth: selected ? 1.8 : 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    private var searchStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(title: "Pick your search engine", subtitle: "Used when you type queries directly into the omnibox.")
            VStack(spacing: 8) {
                ForEach(SearchEngine.allCases, id: \.self) { engine in
                    let selected = viewModel.searchEngine == engine
                    Button {
                        viewModel.searchEngine = engine
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16))
                                .foregroundStyle(selected ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(engine.rawValue)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                                Text(engine.homeURL.replacingOccurrences(of: "https://", with: ""))
                                    .font(.system(size: 11))
                                    .foregroundStyle(tokens.mutedText.swiftUIColor)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .fill(selected ? tokens.accentSoftFill.swiftUIColor : tokens.urlBarBackground.swiftUIColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .strokeBorder(selected ? tokens.accentPrimary.swiftUIColor : tokens.borderSubtle.swiftUIColor, lineWidth: selected ? 1.4 : 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var aiStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(title: "Configure your AI assistant", subtitle: "Runs locally via Apple Foundation Models when available. Always respects tool permission prompts.")
            VStack(spacing: 8) {
                ForEach(AIPersonality.allCases, id: \.self) { mode in
                    let selected = viewModel.aiPersonality == mode
                    Button {
                        viewModel.aiPersonality = mode
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16))
                                .foregroundStyle(selected ? tokens.accentPrimary.swiftUIColor : tokens.mutedText.swiftUIColor)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.rawValue)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                                Text(mode.summary)
                                    .font(.system(size: 12))
                                    .foregroundStyle(tokens.secondaryText.swiftUIColor)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .fill(selected ? tokens.accentSoftFill.swiftUIColor : tokens.urlBarBackground.swiftUIColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .strokeBorder(selected ? tokens.accentPrimary.swiftUIColor : tokens.borderSubtle.swiftUIColor, lineWidth: selected ? 1.4 : 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var themeStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                stepHeader(title: "Choose an appearance", subtitle: "Every theme styles toolbars, sidebars, tabs, cards, and popovers consistently.")
                Spacer()
                Picker("", selection: $viewModel.appearanceMode) {
                    ForEach(AppearanceMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(themeManager.themes) { theme in
                    LunarThemePreviewCard(
                        theme: theme,
                        isSelected: viewModel.selectedThemeID == theme.id
                    ) {
                        withAnimation(LunarDesign.Motion.onboarding(reduceMotion: reduceMotion)) {
                            viewModel.selectedThemeID = theme.id
                        }
                    }
                }
            }
        }
    }

    private var privacyPerformanceStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepHeader(title: "Privacy & performance defaults", subtitle: "Balanced for responsiveness and Apple Silicon battery life.")

            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Strip tracking parameters")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(tokens.primaryText.swiftUIColor)
                        Text("Removes utm_*, fbclid, gclid, and similar tracking tags before loading URLs.")
                            .font(.system(size: 12))
                            .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    }
                    Spacer()
                    Toggle("", isOn: $viewModel.stripTrackingParams)
                        .labelsHidden()
                        .tint(tokens.accentPrimary.swiftUIColor)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: LunarDesign.Radius.md).fill(tokens.urlBarBackground.swiftUIColor))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Operating Mode")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                    Picker("", selection: $viewModel.operatingMode) {
                        ForEach(OperatingMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Eco lowers resident inactive tabs and pauses prefetching to preserve memory and battery.")
                        .font(.system(size: 12))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: LunarDesign.Radius.md).fill(tokens.urlBarBackground.swiftUIColor))
            }
        }
    }

    private var confirmationStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepHeader(title: "You're ready to launch Lunar", subtitle: "Review your choices below. Everything can be changed later.")
            VStack(spacing: 8) {
                summaryRow(label: "Tab Layout", value: viewModel.tabLayout == .vertical ? "Vertical (\(viewModel.verticalSide.rawValue))" : "Horizontal")
                summaryRow(label: "Search Engine", value: viewModel.searchEngine.rawValue)
                summaryRow(label: "AI Assistant", value: viewModel.aiPersonality.rawValue)
                summaryRow(label: "Theme", value: previewTheme.manifest.name)
                summaryRow(label: "Appearance", value: viewModel.appearanceMode.rawValue)
                summaryRow(label: "Operating Mode", value: viewModel.operatingMode.rawValue)
                summaryRow(label: "Tracking Stripping", value: viewModel.stripTrackingParams ? "Enabled" : "Off")
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: LunarDesign.Radius.md).fill(tokens.urlBarBackground.swiftUIColor))
            .overlay(RoundedRectangle(cornerRadius: LunarDesign.Radius.md).strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8))
        }
    }

    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(tokens.secondaryText.swiftUIColor)
            Spacer()
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tokens.primaryText.swiftUIColor)
        }
    }

    private func stepHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(tokens.primaryText.swiftUIColor)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(tokens.secondaryText.swiftUIColor)
        }
    }
}
