import BrowserCore
import Shared
import SwiftUI

@MainActor
public final class LunarOnboardingState: ObservableObject {
    public static let totalSteps = 6
    @Published public var step: Int = 0
    public init() {}
}

/// Pure macOS 26+ Liquid Glass Onboarding experience in San Francisco Pro.
/// Zero neon, zero gradients, zero AI, zero fake chrome.
public struct LunarOnboardingView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var state: LunarOnboardingState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onFinish: () -> Void

    public init(
        browserController: BrowserController,
        state: LunarOnboardingState,
        onFinish: @escaping () -> Void
    ) {
        self.browserController = browserController
        self.state = state
        self.onFinish = onFinish
    }

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86)
    }

    public var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top minimal progress bar
                HStack {
                    Text("Lunar.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.88))
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(0..<LunarOnboardingState.totalSteps, id: \.self) { idx in
                            Capsule()
                                .fill(idx == state.step ? Color.primary : Color.primary.opacity(0.18))
                                .frame(width: idx == state.step ? 20 : 6, height: 6)
                        }
                    }
                    Spacer()
                    Button("Skip") { finish() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.55))
                }
                .padding(.horizontal, 36)
                .padding(.top, 28)

                Spacer()

                // Single focused stage
                VStack(spacing: 24) {
                    switch state.step {
                    case 0: welcomeStep
                    case 1: tabLayoutStep
                    case 2: searchStep
                    case 3: appearanceStep
                    case 4: privacyModeStep
                    default: doneStep
                    }
                }
                .id(state.step)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: 12)),
                    removal: .opacity.combined(with: .offset(y: -12))
                ))
                .frame(maxWidth: 480)
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Spacer()

                // Bottom navigation controls
                HStack {
                    Button {
                        withAnimation(motion) {
                            state.step = max(0, state.step - 1)
                        }
                    } label: {
                        Text("Back")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .opacity(state.step == 0 ? 0 : 1)
                    .disabled(state.step == 0)

                    Spacer()

                    Button {
                        if state.step < LunarOnboardingState.totalSteps - 1 {
                            withAnimation(motion) {
                                state.step += 1
                            }
                        } else {
                            finish()
                        }
                    } label: {
                        Text(state.step == 0 ? "Get Started" : (state.step == LunarOnboardingState.totalSteps - 1 ? "Start Browsing" : "Continue"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.primary))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 28)
            }
        }
        .animation(motion, value: state.step)
    }

    private func finish() {
        var updated = browserController.settings
        updated.hasCompletedOnboarding = true
        browserController.settings = updated
        state.step = 0
        onFinish()
    }

    private var welcomeStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "moon.fill")
                .font(.system(size: 34, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.primary.opacity(0.88))
            Text("Welcome to Lunar.")
                .font(.system(size: 36, weight: .semibold))
                .tracking(-0.8)
            Text("A quiet, native macOS browser built for Apple Silicon with Liquid Glass clarity.")
                .font(.system(size: 14))
                .foregroundStyle(Color.primary.opacity(0.60))
                .multilineTextAlignment(.center)
        }
    }

    private var tabLayoutStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tab layout")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
            Text("Switch anytime in Settings → Look.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.55))

            HStack(spacing: 12) {
                ForEach(TabLayoutMode.allCases, id: \.self) { mode in
                    let selected = browserController.settings.tabLayout == mode
                    Button {
                        withAnimation(motion) {
                            var updated = browserController.settings
                            updated.tabLayout = mode
                            browserController.settings = updated
                        }
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: mode == .vertical ? "sidebar.left" : "rectangle.topthird.inset.filled")
                                .font(.system(size: 24, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(selected ? 0.94 : 0.55))
                            Text(mode.rawValue)
                                .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(Color.primary.opacity(selected ? 0.96 : 0.65))
                            Text(mode == .vertical ? "Floating sidebar" : "Top tab strip")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.primary.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.primary.opacity(selected ? 0.11 : 0.04))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var searchStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Search engine")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
            Text("Used everywhere you type queries. Your start screen stays streamlined either way.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.55))
            VStack(spacing: 6) {
                ForEach(SearchEngine.allCases, id: \.self) { engine in
                    let selected = browserController.settings.searchEngine == engine
                    Button {
                        withAnimation(motion) {
                            var updated = browserController.settings
                            updated.setSearchEngine(engine)
                            browserController.settings = updated
                        }
                    } label: {
                        HStack {
                            Text(engine.rawValue)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? Color.primary.opacity(0.10) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var appearanceStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Appearance")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
            Text("Choose System, Light, or Dark. Lunar adapts natively with Liquid Glass.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.55))
            Picker("", selection: Binding(
                get: { browserController.settings.appearanceMode },
                set: { browserController.setAppearanceMode($0) }
            )) {
                ForEach(AppearanceMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var privacyModeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Privacy & mode")
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.4)
            Toggle("Strip tracking parameters (utm_*, fbclid, gclid)", isOn: $browserController.settings.stripTrackingParameters)
                .font(.system(size: 13))
            VStack(alignment: .leading, spacing: 8) {
                Text("Operating Mode")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.60))
                Picker("", selection: Binding(
                    get: { browserController.settings.operatingMode },
                    set: { browserController.applyOperatingMode($0) }
                )) {
                    ForEach(OperatingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    private var doneStep: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 32, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.primary.opacity(0.88))
            Text("You're all set.")
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.6)
            Text("Tabs: \(browserController.settings.tabLayout.rawValue) · Search: \(browserController.settings.searchEngine.rawValue) · Mode: \(browserController.settings.operatingMode.rawValue)")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.55))
        }
    }
}
