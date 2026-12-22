import Foundation
import Metal
import MetalEngine
import Shared
import Testing

@Suite("MetalEngine Tests")
struct MetalEngineTests {

    @Test("Shaders.metal compiles and all 3 compute pipelines initialize on Apple Silicon")
    func shaderCompilationAndPipelines() {
        let dm = MetalDeviceManager()
        guard dm.capabilities.isMetalAvailable else { return }
        #expect(dm.library != nil)

        let pipeline = ComputePipeline(deviceManager: dm)
        #expect(pipeline.letterboxPipeline != nil)
        #expect(pipeline.fusedPipeline != nil)
        #expect(pipeline.tileStatsPipeline != nil)
    }

    @Test("detect_letterbox_bars detects synthetic black borders accurately")
    func letterboxDetection() {
        let dm = MetalDeviceManager()
        guard let device = dm.device else { return }
        let pipeline = ComputePipeline(deviceManager: dm)

        let w = 64
        let h = 64
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead, .shaderWrite]
        guard let tex = device.makeTexture(descriptor: desc) else { return }

        // Fill rows 16..47 with white (active content), top/bottom rows black (letterbox bars).
        var pixels = [UInt16](repeating: 0, count: w * h * 4)
        let oneHalf: UInt16 = Float16(1.0).bitPattern
        for y in 16..<48 {
            for x in 0..<w {
                let idx = (y * w + x) * 4
                pixels[idx] = oneHalf
                pixels[idx + 1] = oneHalf
                pixels[idx + 2] = oneHalf
                pixels[idx + 3] = oneHalf
            }
        }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: w * 8)

        let bounds = pipeline.detectLetterbox(texture: tex, lumaThreshold: 0.1)
        #expect(bounds?.minY == 16)
        #expect(bounds?.maxY == 47)
        #expect(bounds?.height == 32)
    }

    @Test("fused_cas_and_darkmode_kernel and tile_luminance_stats_kernel execute cleanly")
    func fusedAndTileStatsExecution() {
        let dm = MetalDeviceManager()
        guard let device = dm.device else { return }
        let pipeline = ComputePipeline(deviceManager: dm)

        let w = 32
        let h = 32
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead, .shaderWrite]
        guard let inTex = device.makeTexture(descriptor: desc),
              let outTex = device.makeTexture(descriptor: desc) else { return }

        let val: UInt16 = Float16(0.8).bitPattern
        let pixels = [UInt16](repeating: val, count: w * h * 4)
        inTex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: w * 8)

        let elapsed = pipeline.runFusedPass(
            input: inTex,
            output: outTex,
            uniforms: FusedShaderUniforms(casIntensity: 0.35, darkModeEnabled: 1.0, oledEnabled: 1.0)
        )
        #expect(elapsed != nil)

        let stats = pipeline.computeTileStats(texture: inTex)
        #expect((stats?.count ?? 0) == 4) // 2x2 tiles of 16x16
    }

    @Test("VideoUpscaler bypasses upscaling when input >= output")
    func upscalerBypassLogic() {
        #expect(VideoUpscaler.shouldUpscale(inputWidth: 1280, inputHeight: 720, outputWidth: 2560, outputHeight: 1440) == true)
        #expect(VideoUpscaler.shouldUpscale(inputWidth: 2560, inputHeight: 1440, outputWidth: 1920, outputHeight: 1080) == false)
    }
}
