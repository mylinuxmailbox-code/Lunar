import AppKit
import Foundation

public struct OptionalIntegrationStatus: Equatable, Sendable {
    public let name: String
    public let bundleIdentifier: String
    public let isInstalled: Bool
    public let appURL: URL?
    public let limitationNote: String
}

/// Zero-overhead optional integration helpers.
/// Performs zero background work when disabled or not queried.
/// Never collects credentials or fakes unsupported in-app VPN/password APIs.
public enum OptionalIntegrations {
    public static let protonVPNBundleID = "ch.protonvpn.mac"
    public static let bitwardenBundleID = "com.bitwarden.desktop"

    public static func protonVPNStatus() -> OptionalIntegrationStatus {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: protonVPNBundleID)
        return OptionalIntegrationStatus(
            name: "Proton VPN",
            bundleIdentifier: protonVPNBundleID,
            isInstalled: url != nil,
            appURL: url,
            limitationNote: "Official public macOS SDK for in-app tunnel control is unavailable; Lunar provides optional app handoff only and does not claim active VPN protection."
        )
    }

    public static func bitwardenStatus() -> OptionalIntegrationStatus {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bitwardenBundleID)
        return OptionalIntegrationStatus(
            name: "Bitwarden",
            bundleIdentifier: bitwardenBundleID,
            isInstalled: url != nil,
            appURL: url,
            limitationNote: "Lunar does not store passwords or implement an unofficial Bitwarden API. Use the official Bitwarden desktop app or system AutoFill."
        )
    }

    public static func originLiteNote() -> String {
        "uBlock Origin Lite (GPL-3.0) is distributed for Safari via the App Store. Lunar does not bundle GPL-3.0 rulesets directly; you can load custom WKContentRuleList JSON rules in Privacy Shield."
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
}
