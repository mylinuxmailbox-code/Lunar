import BrowserCore
import SwiftUI
import WebKit

/// Windowed Liquid Glass extension popup overlay — opens an extension's popup or options page
/// cleanly above the current tab without spawning a new browser tab.
public struct ExtensionPopupOverlay: View {
    let entry: LunarExtensionEntry
    let webView: WKWebView?
    let hasOptionsPage: Bool
    let onOpenOptions: () -> Void
    let onClose: () -> Void

    public init(
        entry: LunarExtensionEntry,
        webView: WKWebView?,
        hasOptionsPage: Bool,
        onOpenOptions: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.entry = entry
        self.webView = webView
        self.hasOptionsPage = hasOptionsPage
        self.onOpenOptions = onOpenOptions
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 12, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.primary.opacity(0.85))
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                if hasOptionsPage {
                    Button("Settings") {
                        onOpenOptions()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                ChromeIconButton(systemName: "xmark", helpText: "Close Extension Popup") {
                    onClose()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider().opacity(0.25)

            if !entry.unsupportedPermissions.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.orange)
                        .padding(.top, 1)
                    Text("Uses APIs unavailable in macOS WebKit: \(entry.unsupportedPermissions.joined(separator: ", ")).")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
                Divider().opacity(0.2)
            }

            if let webView {
                WebKitCanvas(webView: webView)
                    .frame(width: 380, height: 460)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.45))
                    Text("No popup page available")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Enable this extension or check that its manifest.json defines action.default_popup or options_ui.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.50))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .frame(width: 380, height: 220)
            }
        }
        .frame(width: 380)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
