import Foundation
import Metal
import Shared

public struct CropBoundsResult: Equatable, Sendable {
    public let minX: UInt32
    public let maxX: UInt32
    public let minY: UInt32
    public let maxY: UInt32

    public var width: UInt32 { maxX >= minX ? (maxX - minX + 1) : 0 }
    public var height: UInt32 { maxY >= minY ? (maxY - minY + 1) : 0 }
}

public struct TileLuminanceStat: Equatable, Sendable {
    public var minLuma: Float
    public var maxLuma: Float
    public var avgLuma: Float
    public var contrastEstimate: Float
}

public struct MediaMaskRectGPU: Equatable, Sendable {
    public var rect: SIMD4<Float>

    public init(x: Float, y: Float, width: Float, height: Float) {
        self.rect = SIMD4<Float>(x, y, width, height)
    }
}

public struct FusedShaderUniforms: Sendable {
    public var casIntensity: Float
    public var darkModeEnabled: Float
    public var darkModeStrength: Float
    public var oledEnabled: Float
    public var oledThreshold: Float
    public var contrastBoost: Float
    public var tintR: Float
    public var tintG: Float
    public var tintB: Float
    public var maskCount: UInt32

    public init(
        casIntensity: Float = 0.35,
        darkModeEnabled: Float = 0.0,
        darkModeStrength: Float = 0.85,
        oledEnabled: Float = 0.0,
        oledThreshold: Float = 0.09,
        contrastBoost: Float = 1.05,
        tintR: Float = 1.0,
        tintG: Float = 1.0,
        tintB: Float = 1.0,
        maskCount: UInt32 = 0
    ) {
        self.casIntensity = casIntensity
        self.darkModeEnabled = darkModeEnabled
        self.darkModeStrength = darkModeStrength
        self.oledEnabled = oledEnabled
        self.oledThreshold = oledThreshold
        self.contrastBoost = contrastBoost
        self.tintR = tintR
        self.tintG = tintG
        self.tintB = tintB
        self.maskCount = maskCount
    }
}

private struct LetterboxUniformsGPU {
    var lumaThreshold: Float
    var width: UInt32
    var height: UInt32
}

/// Manages compiled Metal compute pipelines for `detect_letterbox_bars`,
/// `fused_cas_and_darkmode_kernel`, and `tile_luminance_stats_kernel`.
public final class ComputePipeline: @unchecked Sendable {
    public let deviceManager: MetalDeviceManager
    public let letterboxPipeline: MTLComputePipelineState?
    public let fusedPipeline: MTLComputePipelineState?
    public let tileStatsPipeline: MTLComputePipelineState?

    public static let defaultThreadgroupSize = MTLSize(width: 16, height: 16, depth: 1)

    public init(deviceManager: MetalDeviceManager) {
        self.deviceManager = deviceManager
        guard let device = deviceManager.device, let library = deviceManager.library else {
            self.letterboxPipeline = nil
            self.fusedPipeline = nil
            self.tileStatsPipeline = nil
            return
        }

        self.letterboxPipeline = library.makeFunction(name: "detect_letterbox_bars").flatMap {
            try? device.makeComputePipelineState(function: $0)
        }
        self.fusedPipeline = library.makeFunction(name: "fused_cas_and_darkmode_kernel").flatMap {
            try? device.makeComputePipelineState(function: $0)
        }
        self.tileStatsPipeline = library.makeFunction(name: "tile_luminance_stats_kernel").flatMap {
            try? device.makeComputePipelineState(function: $0)
        }
    }

    public func detectLetterbox(
        texture: MTLTexture,
        lumaThreshold: Float = 0.04
    ) -> CropBoundsResult? {
        guard let device = deviceManager.device,
              let queue = deviceManager.commandQueue,
              let pipeline = letterboxPipeline,
              let cmdBuffer = queue.makeCommandBuffer(),
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        var initial: [UInt32] = [UInt32(texture.width), 0, UInt32(texture.height), 0]
        guard let outBuf = device.makeBuffer(bytes: &initial, length: MemoryLayout<UInt32>.stride * 4, options: .storageModeShared) else {
            return nil
        }
        var uniforms = LetterboxUniformsGPU(
            lumaThreshold: lumaThreshold,
            width: UInt32(texture.width),
            height: UInt32(texture.height)
        )

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBuffer(outBuf, offset: 0, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<LetterboxUniformsGPU>.stride, index: 1)

        let tg = Self.defaultThreadgroupSize
        let groups = MTLSize(
            width: (texture.width + tg.width - 1) / tg.width,
            height: (texture.height + tg.height - 1) / tg.height,
            depth: 1
        )
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: tg)
        encoder.endEncoding()
        cmdBuffer.commit()
        cmdBuffer.waitUntilCompleted()

        let ptr = outBuf.contents().bindMemory(to: UInt32.self, capacity: 4)
        return CropBoundsResult(minX: ptr[0], maxX: ptr[1], minY: ptr[2], maxY: ptr[3])
    }

    public func computeTileStats(texture: MTLTexture) -> [TileLuminanceStat]? {
        guard let device = deviceManager.device,
              let queue = deviceManager.commandQueue,
              let pipeline = tileStatsPipeline,
              let cmdBuffer = queue.makeCommandBuffer(),
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        let tg = Self.defaultThreadgroupSize
        let groupsX = (texture.width + tg.width - 1) / tg.width
        let groupsY = (texture.height + tg.height - 1) / tg.height
        let tileCount = max(1, groupsX * groupsY)

        guard let outBuf = device.makeBuffer(length: MemoryLayout<TileLuminanceStat>.stride * tileCount, options: .storageModeShared) else {
            return nil
        }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBuffer(outBuf, offset: 0, index: 0)
        encoder.dispatchThreadgroups(MTLSize(width: groupsX, height: groupsY, depth: 1), threadsPerThreadgroup: tg)
        encoder.endEncoding()
        cmdBuffer.commit()
        cmdBuffer.waitUntilCompleted()

        let ptr = outBuf.contents().bindMemory(to: TileLuminanceStat.self, capacity: tileCount)
        return Array(UnsafeBufferPointer(start: ptr, count: tileCount))
    }

    public func runFusedPass(
        input: MTLTexture,
        output: MTLTexture,
        uniforms: FusedShaderUniforms,
        masks: [MediaMaskRectGPU] = []
    ) -> Double? {
        guard let device = deviceManager.device,
              let queue = deviceManager.commandQueue,
              let pipeline = fusedPipeline,
              let cmdBuffer = queue.makeCommandBuffer(),
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        var u = uniforms
        u.maskCount = UInt32(masks.count)

        let maskBuffer: MTLBuffer?
        if masks.isEmpty {
            var empty = MediaMaskRectGPU(x: -1, y: -1, width: 0, height: 0)
            maskBuffer = device.makeBuffer(bytes: &empty, length: MemoryLayout<MediaMaskRectGPU>.stride, options: .storageModeShared)
        } else {
            maskBuffer = masks.withUnsafeBytes { bytes in
                device.makeBuffer(bytes: bytes.baseAddress!, length: bytes.count, options: .storageModeShared)
            }
        }
        guard let maskBuffer else { return nil }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(input, index: 0)
        encoder.setTexture(output, index: 1)
        encoder.setBytes(&u, length: MemoryLayout<FusedShaderUniforms>.stride, index: 0)
        encoder.setBuffer(maskBuffer, offset: 0, index: 1)

        let tg = Self.defaultThreadgroupSize
        let groups = MTLSize(
            width: (output.width + tg.width - 1) / tg.width,
            height: (output.height + tg.height - 1) / tg.height,
            depth: 1
        )
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: tg)
        encoder.endEncoding()

        let start = CFAbsoluteTimeGetCurrent()
        cmdBuffer.commit()
        cmdBuffer.waitUntilCompleted()
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        return elapsedMs
    }
}
