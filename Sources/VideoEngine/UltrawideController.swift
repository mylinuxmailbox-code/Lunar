import CoreGraphics
import Foundation
import Shared

public struct UltrawideTransform: Equatable, Sendable {
    public let scaleX: CGFloat
    public let scaleY: CGFloat
    public let cropRect: CGRect
    public let isUltrawideDisplay: Bool
    public let distortionWarning: String?
}

/// Computes geometry transforms for ultrawide displays (aspect ratio >= 2.1).
public enum UltrawideController {
    public static let ultrawideAspectThreshold: CGFloat = 2.1

    public static func isUltrawide(displaySize: CGSize) -> Bool {
        guard displaySize.height > 0 else { return false }
        return (displaySize.width / displaySize.height) >= ultrawideAspectThreshold
    }

    public static func computeTransform(
        videoSize: CGSize,
        displaySize: CGSize,
        activeCropNorm: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
        mode: UltrawideMode
    ) -> UltrawideTransform {
        let uw = isUltrawide(displaySize: displaySize)
        guard videoSize.width > 0, videoSize.height > 0, displaySize.width > 0, displaySize.height > 0 else {
            return UltrawideTransform(scaleX: 1, scaleY: 1, cropRect: activeCropNorm, isUltrawideDisplay: uw, distortionWarning: nil)
        }

        let videoAspect = (videoSize.width * activeCropNorm.width) / max(1, videoSize.height * activeCropNorm.height)
        let displayAspect = displaySize.width / displaySize.height

        switch mode {
        case .nativeAspect:
            return UltrawideTransform(scaleX: 1, scaleY: 1, cropRect: activeCropNorm, isUltrawideDisplay: uw, distortionWarning: nil)

        case .smartAutoFill:
            let fillScale = max(displayAspect / videoAspect, videoAspect / displayAspect)
            let clamped = min(fillScale, 1.45)
            return UltrawideTransform(scaleX: clamped, scaleY: clamped, cropRect: activeCropNorm, isUltrawideDisplay: uw, distortionWarning: nil)

        case .ultrawideStretch:
            let stretchX = displayAspect / videoAspect
            return UltrawideTransform(
                scaleX: max(1.0, stretchX),
                scaleY: 1.0,
                cropRect: activeCropNorm,
                isUltrawideDisplay: uw,
                distortionWarning: abs(stretchX - 1.0) > 0.05 ? "Ultrawide Stretch alters horizontal proportions." : nil
            )
        }
    }
}
