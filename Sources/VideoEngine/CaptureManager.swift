import AppKit
import CoreMedia
import CoreVideo
import Foundation
import MetalEngine
import ScreenCaptureKit
import Shared

/// Manages ScreenCaptureKit window capture bridged into Metal textures via `TextureBridge`.
/// Stops capture immediately on pause or exit; never runs a permanent capture loop.
@MainActor
public final class CaptureManager: NSObject, ObservableObject {
    @Published private(set) public var isCapturing: Bool = false
    @Published private(set) public var lastError: String?

    private var stream: SCStream?
    private let renderer: MetalRenderer

    public init(renderer: MetalRenderer) {
        self.renderer = renderer
        super.init()
    }

    public func startCapturing(windowID: CGWindowID, width: Int, height: Int) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scWindow = content.windows.first(where: { $0.windowID == windowID }) else {
            throw LunarError.captureUnavailable("Target Lunar window was not found in shareable content.")
        }

        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let config = SCStreamConfiguration()
        config.width = max(1, width)
        config.height = max(1, height)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.queueDepth = 3

        let newStream = SCStream(filter: filter, configuration: config, delegate: nil)
        try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .global(qos: .userInteractive))
        try await newStream.startCapture()

        self.stream = newStream
        self.isCapturing = true
        self.lastError = nil
    }

    public func stopCapturing() async {
        guard let stream else { return }
        try? await stream.stopCapture()
        self.stream = nil
        self.isCapturing = false
        renderer.textureBridge.flush()
    }
}

extension CaptureManager: SCStreamOutput {
    nonisolated public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        _ = renderer.textureBridge.makeTexture(from: pixelBuffer)
    }
}
