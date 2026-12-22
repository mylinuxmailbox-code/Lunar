import BrowserCore
import MetalEngine
import Shared
import SwiftUI
import ThemeEngine

@MainActor
public final class PerformanceHUDViewModel: ObservableObject {
    @Published public var snapshot: PerformanceSnapshot?
    @Published public var lastOptimizedMessage: String = ""
    public init() {}
}

public struct PerformanceHUDView: View {
    @ObservedObject var browserController: BrowserController
    let renderer: MetalRenderer
    @ObservedObject var viewModel: PerformanceHUDViewModel
    let tokens: LunarThemeTokens

    public init(
        browserController: BrowserController,
        renderer: MetalRenderer,
        viewModel: PerformanceHUDViewModel,
        tokens: LunarThemeTokens
    ) {
        self.browserController = browserController
        self.renderer = renderer
        self.viewModel = viewModel
        self.tokens = tokens
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LunarDesign.Spacing.md) {
                HStack {
                    Text("Resource Intelligence")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                    Spacer()
                    Button("Sample") {
                        Task {
                            let snap = await renderer.metricsStore.captureSnapshot()
                            viewModel.snapshot = snap
                        }
                    }
                    .controlSize(.small)
                }

                Picker("", selection: Binding(
                    get: { browserController.settings.operatingMode },
                    set: { browserController.applyOperatingMode($0) }
                )) {
                    ForEach(OperatingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Tabs: \(browserController.residentWebViewCount) resident · \(browserController.tabManager.hibernatedCount) hibernated")
                        .font(.system(size: 11))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    Spacer()
                }

                Button {
                    let count = browserController.optimizeMemoryNow()
                    viewModel.lastOptimizedMessage = count > 0
                        ? "Hibernated \(count) inactive tab(s)."
                        : "Memory already within target."
                } label: {
                    Text("Optimize Memory Now")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                                .fill(tokens.accentSoftFill.swiftUIColor)
                        )
                }
                .buttonStyle(.plain)

                if !viewModel.lastOptimizedMessage.isEmpty {
                    Text(viewModel.lastOptimizedMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                }

                sectionDivider

                infoRow("GPU", renderer.deviceManager.capabilities.deviceName)
                infoRow("MetalFX Spatial", renderer.deviceManager.capabilities.supportsMetalFXSpatial ? "Supported" : "Unavailable")
                infoRow("Low Power Mode", ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")

                sectionDivider

                Toggle("MetalFX Upscaling", isOn: $browserController.settings.isMetalFXEnabled)
                    .font(.system(size: 12))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                Picker("Scaling", selection: $browserController.settings.scalingMode) {
                    ForEach(ScalingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .font(.system(size: 12))
                Picker("Sharpening", selection: Binding(
                    get: { browserController.settings.sharpeningMode },
                    set: { mode in
                        browserController.settings.sharpeningMode = mode
                        browserController.settings.casIntensity = mode.defaultCASIntensity
                    }
                )) {
                    ForEach(SharpeningMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .font(.system(size: 12))
                Picker("Ultrawide", selection: $browserController.settings.ultrawideMode) {
                    ForEach(UltrawideMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .font(.system(size: 12))

                sectionDivider

                Toggle("Strip Tracking Params", isOn: $browserController.settings.stripTrackingParameters)
                    .font(.system(size: 12))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                Toggle("Low-Bandwidth Mode", isOn: $browserController.settings.lowBandwidthMode)
                    .font(.system(size: 12))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                Text("Stripped: \(browserController.privacyEngine.strippedParameterCount) · Disposable: \(browserController.privacyEngine.disposableTabIDs.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(tokens.mutedText.swiftUIColor)

                if let snapshot = viewModel.snapshot {
                    sectionDivider
                    infoRow("Measured RAM", String(format: "%.1f MB", snapshot.physicalMemoryMB))
                    infoRow("Measured CPU Time", String(format: "%.2f s", snapshot.cpuTimeSeconds))
                    if let gpuMs = snapshot.gpuFrameTimeMs {
                        infoRow("Measured GPU Pass", String(format: "%.2f ms", gpuMs))
                    } else {
                        Text("GPU Utilization: Unavailable (no public per-app API)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(tokens.mutedText.swiftUIColor)
                    }
                }
            }
            .padding(LunarDesign.Spacing.lg)
        }
        .frame(width: 296)
        .frame(maxHeight: 520)
        .background(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                .fill(tokens.elevatedSurface.swiftUIColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(tokens.isDark ? 0.45 : 0.14), radius: 18, y: 8)
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(tokens.separator.swiftUIColor)
            .frame(height: 0.8)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(tokens.secondaryText.swiftUIColor)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(tokens.primaryText.swiftUIColor)
                .lineLimit(1)
        }
    }
}
