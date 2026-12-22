import CoreVideo
import Foundation
import Metal

/// Zero-copy `CVPixelBuffer` -> `MTLTexture` bridge backed by `CVMetalTextureCache`.
public final class TextureBridge: @unchecked Sendable {
    private var textureCache: CVMetalTextureCache?

    public init(device: MTLDevice?) {
        guard let device else { return }
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        self.textureCache = cache
    }

    public func makeTexture(from pixelBuffer: CVPixelBuffer, pixelFormat: MTLPixelFormat = .bgra8Unorm) -> MTLTexture? {
        guard let textureCache else { return nil }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        var cvTexture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            textureCache,
            pixelBuffer,
            nil,
            pixelFormat,
            width,
            height,
            0,
            &cvTexture
        )
        guard status == kCVReturnSuccess, let cvTexture else { return nil }
        return CVMetalTextureGetTexture(cvTexture)
    }

    public func flush() {
        guard let textureCache else { return }
        CVMetalTextureCacheFlush(textureCache, 0)
    }
}
