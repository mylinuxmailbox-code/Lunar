import Foundation

public struct VideoGeometryPayload: Codable, Equatable, Sendable {
    public let videoID: String
    public let videoWidth: Double
    public let videoHeight: Double
    public let rectX: Double
    public let rectY: Double
    public let rectWidth: Double
    public let rectHeight: Double
    public let isFullscreen: Bool
    public let isPlaying: Bool
    public let devicePixelRatio: Double

    public static func parse(from raw: Any) -> VideoGeometryPayload? {
        guard let dict = raw as? [String: Any],
              let videoID = dict["videoID"] as? String,
              let vw = dict["videoWidth"] as? Double,
              let vh = dict["videoHeight"] as? Double,
              let rx = dict["rectX"] as? Double,
              let ry = dict["rectY"] as? Double,
              let rw = dict["rectWidth"] as? Double,
              let rh = dict["rectHeight"] as? Double else {
            return nil
        }
        return VideoGeometryPayload(
            videoID: videoID,
            videoWidth: max(0, vw),
            videoHeight: max(0, vh),
            rectX: rx,
            rectY: ry,
            rectWidth: max(0, rw),
            rectHeight: max(0, rh),
            isFullscreen: dict["isFullscreen"] as? Bool ?? false,
            isPlaying: dict["isPlaying"] as? Bool ?? false,
            devicePixelRatio: max(1.0, dict["devicePixelRatio"] as? Double ?? 1.0)
        )
    }
}

@MainActor
public final class FullscreenDetector: ObservableObject {
    @Published public var isFullscreen: Bool = false
    @Published public var latestPayload: VideoGeometryPayload?

    public init() {}

    public func handleGeometry(_ payload: VideoGeometryPayload) {
        latestPayload = payload
        isFullscreen = payload.isFullscreen
    }
}
