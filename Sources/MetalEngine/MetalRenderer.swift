import Foundation
import Metal
import Shared

/// High-level coordinator combining `MetalDeviceManager`, `ComputePipeline`, `VideoUpscaler`,
/// and `TextureBridge` with optional performance telemetry reporting.
public final class MetalRenderer: @unchecked Sendable {
    public let deviceManager: MetalDeviceManager
    public let computePipeline: ComputePipeline
    public let videoUpscaler: VideoUpscaler
    public let textureBridge: TextureBridge
    public let metricsStore: PerformanceMetricsStore

    public init(metricsStore: PerformanceMetricsStore = PerformanceMetricsStore()) {
        let dm = MetalDeviceManager()
        self.deviceManager = dm
        self.computePipeline = ComputePipeline(deviceManager: dm)
        self.videoUpscaler = VideoUpscaler(deviceManager: dm)
        self.textureBridge = TextureBridge(device: dm.device)
        self.metricsStore = metricsStore
    }

    public func processFrame(
        input: MTLTexture,
        output: MTLTexture,
        settings: AppSettings,
        masks: [MediaMaskRectGPU] = []
    ) -> Double? {
        let uniforms = FusedShaderUniforms(
            casIntensity: settings.scalingMode == .off ? 0 : settings.clampedCASIntensity(),
            darkModeEnabled: settings.isAdaptiveDarkModeEnabled ? 1.0 : 0.0,
            darkModeStrength: 0.85,
            oledEnabled: settings.isOLEDTrueBlackEnabled ? 1.0 : 0.0,
            oledThreshold: settings.clampedOLEDThreshold(),
            contrastBoost: 1.04,
            maskCount: UInt32(masks.count)
        )
        return computePipeline.runFusedPass(input: input, output: output, uniforms: uniforms, masks: masks)
    }
}
