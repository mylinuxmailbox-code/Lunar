import Foundation
import WebKit

public enum VideoGeometryBridge {
    public static let messageHandlerName = "lunarVideoGeometry"

    @MainActor
    public static func makeUserScript() -> WKUserScript {
        let source = """
        (function() {
            'use strict';
            function sendVideoState() {
                const video = document.querySelector('video');
                if (!video) { return; }
                const r = video.getBoundingClientRect();
                const payload = {
                    videoID: video.id || 'primary-video',
                    videoWidth: video.videoWidth || 0,
                    videoHeight: video.videoHeight || 0,
                    rectX: r.x || 0,
                    rectY: r.y || 0,
                    rectWidth: r.width || 0,
                    rectHeight: r.height || 0,
                    isFullscreen: Boolean(document.fullscreenElement || document.webkitFullscreenElement),
                    isPlaying: !video.paused && !video.ended,
                    devicePixelRatio: window.devicePixelRatio || 1.0
                };
                try {
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
                        window.webkit.messageHandlers.\(messageHandlerName).postMessage(payload);
                    }
                } catch (_) {}
            }
            document.addEventListener('fullscreenchange', sendVideoState);
            window.addEventListener('resize', sendVideoState);
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
    }
}
