import Foundation

/// Builds CSS and uniform configurations for Adaptive Dark Mode & OLED True-Black rendering.
/// Clearly separates DOM/CSS transformations from GPU post-processing on app-owned textures.
public enum AdaptiveDarkMode {
    public static func makeStylesheet(
        enabled: Bool,
        oledTrueBlack: Bool,
        preserveMedia: Bool
    ) -> String {
        guard enabled else { return "" }
        let bg = oledTrueBlack ? "#000000" : "#111216"
        let surface = oledTrueBlack ? "#08080A" : "#1B1D24"
        let mediaRule = preserveMedia ? """
        img, video, canvas, picture, svg {
            filter: none !important;
        }
        """ : ""
        return """
        :root {
            color-scheme: dark !important;
        }
        html, body {
            background-color: \(bg) !important;
            color: #ECECF1 !important;
        }
        header, nav, aside, main, section, article, footer {
            background-color: \(surface);
        }
        \(mediaRule)
        """
    }
}
