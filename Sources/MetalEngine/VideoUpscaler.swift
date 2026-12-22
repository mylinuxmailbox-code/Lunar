import Foundation
import Metal
import MetalFX
import Shared

/// MetalFX Spatial Upscaling pipeline wrapper with automatic bypass when input >= output.
public final class VideoUpscaler: @unchecked Sendable {
    private let deviceManager: MetalDeviceManager
    private var scaler: MTLFXSpatialScaler?
    private var configuredInputSize: (Int, Int) = (0, 0)
    private var configuredOutputSize: (Int, Int) = (0, 0)

    public init(deviceManager: MetalDeviceManager) {
        self.deviceManager = deviceManager
    }

    public static func shouldUpscale(inputWidth: Int, inputHeight: Int, outputWidth: Int, outputHeight: Int) -> Bool {
        guard inputWidth > 0, inputHeight > 0, outputWidth > 0, outputHeight > 0 else { return false }
        return inputWidth < outputWidth || inputHeight < outputHeight
    }

    public func upscale(input: MTLTexture, output: MTLTexture, commandBuffer: MTLCommandBuffer) -> Bool {
        guard deviceManager.capabilities.supportsMetalFXSpatial,
              let device = deviceManager.device,
              Self.shouldUpscale(
                  inputWidth: input.width,
                  inputHeight: input.height,
                  outputWidth: output.width,
                  outputHeight: output.height
              ) else {
            return false
        }

        if configuredInputSize != (input.width, input.height) || configuredOutputSize != (output.width, output.height) || scaler == nil {
            let desc = MTLFXSpatialScalerDescriptor()
            desc.inputWidth = input.width
            desc.inputHeight = input.height
            desc.outputWidth = output.width
            desc.outputHeight = output.height
            desc.colorTextureFormat = input.pixelFormat
            desc.outputTextureFormat = output.pixelFormat
            desc.colorProcessingMode = .perceptual
            scaler = desc.makeSpatialScaler(device: device)
            configuredInputSize = (input.width, input.height)
            configuredOutputSize = (output.width, output.height)
        }

        guard let scaler else { return false }
        scaler.colorTexture = input
        scaler.outputTexture = output
        scaler.encode(commandBuffer: commandBuffer)
        return true
    }
}
