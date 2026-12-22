import Foundation
import Metal
import MetalFX
import Shared

public struct MetalDeviceCapabilities: Equatable, Sendable {
    public let deviceName: String
    public let isMetalAvailable: Bool
    public let supportsMetalFXSpatial: Bool
    public let supportsRayTracing: Bool
    public let recommendedMaxWorkingSetBytes: UInt64
    public let maxThreadsPerThreadgroup: Int
}

public final class MetalDeviceManager: @unchecked Sendable {
    public let device: MTLDevice?
    public let commandQueue: MTLCommandQueue?
    public let library: MTLLibrary?
    public let capabilities: MetalDeviceCapabilities

    public init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()

        let fxSupported = dev.map { MTLFXSpatialScalerDescriptor.supportsDevice($0) } ?? false
        let rtSupported = dev?.supportsRaytracing ?? false

        self.capabilities = MetalDeviceCapabilities(
            deviceName: dev?.name ?? "Unavailable",
            isMetalAvailable: dev != nil,
            supportsMetalFXSpatial: fxSupported,
            supportsRayTracing: rtSupported,
            recommendedMaxWorkingSetBytes: dev?.recommendedMaxWorkingSetSize ?? 0,
            maxThreadsPerThreadgroup: dev?.maxThreadsPerThreadgroup.width ?? 0
        )

        if let dev {
            self.library = Self.loadShaderLibrary(device: dev)
        } else {
            self.library = nil
        }
    }

    private static func loadShaderLibrary(device: MTLDevice) -> MTLLibrary? {
        if let url = Bundle.module.url(forResource: "Shaders", withExtension: "metal"),
           let source = try? String(contentsOf: url, encoding: .utf8),
           let lib = try? device.makeLibrary(source: source, options: nil) {
            return lib
        }
        LunarLogger.metal.error("Failed to load bundled Shaders.metal resource.")
        return nil
    }
}
