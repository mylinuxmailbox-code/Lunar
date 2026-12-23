import Foundation
import WebKit

/// Creates configured `WKWebView` instances for Lunar workspaces.
@MainActor
public enum WebViewFactory {
    /// Returns true only when CSS contains meaningful rules (ignores empty strings and whitespace/comments).
    public static func hasMeaningfulCSS(_ css: String) -> Bool {
        let stripped = css
            .replacingOccurrences(of: #"/\*[\s\S]*?\*/"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return !stripped.isEmpty
    }

    public static func makeWebView(
        dataStore: WKWebsiteDataStore,
        contentBlocker: ContentBlocker,
        contentBlockingEnabled: Bool,
        cssOverride: String = "",
        webExtensionController: WKWebExtensionController? = nil
    ) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        if let webExtensionController {
            config.webExtensionController = webExtensionController
        }
        // Match the host Mac's actual installed Safari version so sites don't treat WKWebView
        // as an unsupported legacy browser (never spoofs an artificial version).
        if let safariToken = Self.hostSafariUserAgentToken() {
            config.applicationNameForUserAgent = safariToken
        }
        config.preferences.isElementFullscreenEnabled = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let controller = config.userContentController
        contentBlocker.attach(to: controller, enabled: contentBlockingEnabled)

        if hasMeaningfulCSS(cssOverride) {
            let encoded = jsonEncode(cssOverride)
            // Inject once at documentEnd with zero MutationObserver/subtree overhead.
            let script = WKUserScript(
                source: """
                (function() {
                    const id = 'lunar-theme-override';
                    const parent = document.head || document.documentElement;
                    if (!parent) { return; }
                    let el = document.getElementById(id);
                    if (!el) {
                        el = document.createElement('style');
                        el.id = id;
                        parent.appendChild(el);
                    }
                    el.textContent = \(encoded);
                })();
                """,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true,
                in: .defaultClient
            )
            controller.addUserScript(script)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        return webView
    }

    /// Reads the host Mac's real Safari version (e.g. `Version/27.3 Safari/605.1.15`).
    public static func hostSafariUserAgentToken() -> String? {
        let paths = [
            "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/Info.plist",
            "/Applications/Safari.app/Contents/Info.plist"
        ]
        for path in paths {
            if let dict = NSDictionary(contentsOfFile: path),
               let version = dict["CFBundleShortVersionString"] as? String,
               !version.isEmpty {
                return "Version/\(version) Safari/605.1.15"
            }
        }
        return nil
    }

    public static func jsonEncode(_ string: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [string], options: []),
              let str = String(data: data, encoding: .utf8),
              str.count >= 2 else {
            return "\"\""
        }
        return String(str.dropFirst().dropLast())
    }
}
