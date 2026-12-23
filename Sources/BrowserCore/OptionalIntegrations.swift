import AppKit
import Foundation

public struct OptionalIntegrationStatus: Equatable, Sendable {
    public let name: String
    public let bundleIdentifier: String
    public let isInstalled: Bool
    public let appURL: URL?
    public let downloadURL: URL
    public let downloadLabel: String
    public let limitationNote: String
}

/// Zero-overhead optional integration helpers.
/// Performs zero background work when disabled or not queried.
/// Never collects credentials or fakes unsupported in-app VPN/extension APIs.
public enum OptionalIntegrations {
    public static let protonVPNBundleID = "ch.protonvpn.mac"
    public static let bitwardenBundleID = "com.bitwarden.desktop"
    public static let uBlockOriginLiteBundleIDs: [String] = [
        "com.raymondhill.uBlock-Origin-Lite",
        "com.gorhill.uBlockOriginLite"
    ]

    public static let protonVPNDownloadURL = URL(string: "https://protonvpn.com/download-macos")!
    public static let bitwardenDownloadURL = URL(string: "https://bitwarden.com/download/")!
    public static let uBlockOriginLiteAppStoreURL = URL(string: "https://apps.apple.com/app/ublock-origin-lite/id6745342698")!

    public static func protonVPNStatus() -> OptionalIntegrationStatus {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: protonVPNBundleID)
            ?? findAppByName("ProtonVPN.app")
            ?? findAppByName("Proton VPN.app")
        return OptionalIntegrationStatus(
            name: "Proton VPN",
            bundleIdentifier: protonVPNBundleID,
            isInstalled: url != nil,
            appURL: url,
            downloadURL: protonVPNDownloadURL,
            downloadLabel: "Download",
            limitationNote: "Optional app handoff only; Lunar does not collect credentials or claim active VPN protection."
        )
    }

    public static func bitwardenStatus() -> OptionalIntegrationStatus {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bitwardenBundleID)
            ?? findAppByName("Bitwarden.app")
        return OptionalIntegrationStatus(
            name: "Bitwarden",
            bundleIdentifier: bitwardenBundleID,
            isInstalled: url != nil,
            appURL: url,
            downloadURL: bitwardenDownloadURL,
            downloadLabel: "Download",
            limitationNote: "Lunar does not store passwords. Use the official Bitwarden app or macOS AutoFill."
        )
    }

    /// Auto-detects uBlock Origin Lite anywhere in standard Applications folders or via Launch Services.
    public static func uBlockOriginLiteStatus() -> OptionalIntegrationStatus {
        var foundURL: URL?
        for id in uBlockOriginLiteBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                foundURL = url
                break
            }
        }
        if foundURL == nil {
            foundURL = findAppByName("uBlock Origin Lite.app")
        }
        return OptionalIntegrationStatus(
            name: "uBlock Origin Lite",
            bundleIdentifier: uBlockOriginLiteBundleIDs[0],
            isInstalled: foundURL != nil,
            appURL: foundURL,
            downloadURL: uBlockOriginLiteAppStoreURL,
            downloadLabel: "App Store",
            limitationNote: foundURL != nil
                ? "Detected on this Mac. Safari extensions cannot run directly inside third-party WKWebView; Open launches the app alongside Lunar's built-in content blocker."
                : "Not installed. Get the official GPL-3.0 Safari extension on the Mac App Store."
        )
    }

    public static func originLiteNote() -> String {
        uBlockOriginLiteStatus().limitationNote
    }

    @MainActor
    public static func openOrDownload(_ status: OptionalIntegrationStatus) {
        if let appURL = status.appURL {
            NSWorkspace.shared.open(appURL)
        } else {
            NSWorkspace.shared.open(status.downloadURL)
        }
    }

    @MainActor
    @discardableResult
    public static func launchApp(bundleIdentifier: String) -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }
        NSWorkspace.shared.open(url)
        return true
    }

    private static func findAppByName(_ appName: String) -> URL? {
        let fm = FileManager.default
        let searchDirs = [
            URL(fileURLWithPath: "/Applications"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]
        for dir in searchDirs {
            let candidate = dir.appendingPathComponent(appName)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }
}
