import AppKit
import SwiftUI
import WebKit

/// Full-bleed edge-to-edge WKWebView container.
/// Zero card frames, zero borders, zero padding, zero shadows.
public struct WebKitCanvas: NSViewRepresentable {
    public let webView: WKWebView?

    public init(webView: WKWebView?) {
        self.webView = webView
    }

    public func makeNSView(context: Context) -> NSView {
        let host = NSView(frame: .zero)
        host.wantsLayer = true
        if let webView {
            attach(webView, to: host)
        }
        return host
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        if nsView.subviews.first !== webView {
            nsView.subviews.forEach { $0.removeFromSuperview() }
            if let webView {
                attach(webView, to: nsView)
            }
        }
    }

    private func attach(_ webView: WKWebView, to host: NSView) {
        webView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            webView.topAnchor.constraint(equalTo: host.topAnchor),
            webView.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
    }
}
