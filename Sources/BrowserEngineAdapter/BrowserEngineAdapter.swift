import Foundation
import Shared
import WebKit

/// Clean engine boundary isolating WebKit specifics from the rest of Lunar.
@MainActor
public protocol BrowserEngineAdapter: AnyObject {
    var currentURL: URL? { get }
    var currentTitle: String? { get }
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    var isLoading: Bool { get }

    func load(_ url: URL)
    func goBack()
    func goForward()
    func reload()
    func stopLoading()
    func evaluateJavaScriptString(_ script: String) async -> String?
    func tearDown()
}

/// Default Apple WebKit implementation backed by a single `WKWebView`.
@MainActor
public final class WebKitEngineAdapter: BrowserEngineAdapter {
    public let webView: WKWebView

    public init(webView: WKWebView) {
        self.webView = webView
    }

    public var currentURL: URL? { webView.url }
    public var currentTitle: String? { webView.title }
    public var canGoBack: Bool { webView.canGoBack }
    public var canGoForward: Bool { webView.canGoForward }
    public var isLoading: Bool { webView.isLoading }

    public func load(_ url: URL) {
        webView.load(URLRequest(url: url))
    }

    public func goBack() { webView.goBack() }
    public func goForward() { webView.goForward() }
    public func reload() { webView.reload() }
    public func stopLoading() { webView.stopLoading() }

    public func evaluateJavaScriptString(_ script: String) async -> String? {
        await withCheckedContinuation { continuation in
            webView.evaluateJavaScript(script) { result, _ in
                continuation.resume(returning: result as? String)
            }
        }
    }

    public func tearDown() {
        webView.stopLoading()
        webView.pauseAllMediaPlayback(completionHandler: nil)
        webView.closeAllMediaPresentations(completionHandler: nil)
        webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
        webView.removeFromSuperview()
    }
}
