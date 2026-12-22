import Foundation
import Shared

public enum SitePermissionKind: String, Codable, CaseIterable, Sendable {
    case camera
    case microphone
    case location
    case notifications
    case autoplay
    case popups
}

public enum SitePermissionDecision: String, Codable, Sendable {
    case allow
    case ask
    case block
}

public struct PrivacyDiagnostics: Sendable, Equatable {
    public let trackedParametersStripped: Int
    public let blockedPopups: Int
    public let disposableSessionsActive: Int

    public init(
        trackedParametersStripped: Int,
        blockedPopups: Int,
        disposableSessionsActive: Int
    ) {
        self.trackedParametersStripped = trackedParametersStripped
        self.blockedPopups = blockedPopups
        self.disposableSessionsActive = disposableSessionsActive
    }
}

/// Manages privacy rules, tracking-parameter cleanup, per-site permissions, and disposable sessions.
@MainActor
public final class PrivacyEngine: ObservableObject {
    @Published private(set) public var sitePermissions: [String: [SitePermissionKind: SitePermissionDecision]] = [:]
    @Published private(set) public var strippedParameterCount: Int = 0
    @Published private(set) public var blockedPopupCount: Int = 0
    @Published private(set) public var disposableTabIDs: Set<UUID> = []

    /// Known tracking query parameters stripped when enabled.
    public nonisolated static let trackingParameterNames: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "utm_id", "utm_name", "gclid", "fbclid", "msclkid", "dclid", "yclid",
        "mc_cid", "mc_eid", "igshid", "ref_src", "ref_url", "_hsenc", "_hsmi"
    ]

    public init() {}

    public func setPermission(_ decision: SitePermissionDecision, for kind: SitePermissionKind, host: String) {
        let normalized = host.lowercased()
        var entry = sitePermissions[normalized] ?? [:]
        entry[kind] = decision
        sitePermissions[normalized] = entry
    }

    public func permission(for kind: SitePermissionKind, host: String) -> SitePermissionDecision {
        sitePermissions[host.lowercased()]?[kind] ?? .ask
    }

    public func registerDisposableTab(_ id: UUID) {
        disposableTabIDs.insert(id)
    }

    public func unregisterDisposableTab(_ id: UUID) {
        disposableTabIDs.remove(id)
    }

    public func recordBlockedPopup() {
        blockedPopupCount += 1
    }

    public func sanitizeURLIfNeeded(_ url: URL, enabled: Bool) -> URL {
        guard enabled else { return url }
        let (clean, removed) = Self.stripTrackingParameters(from: url)
        if removed > 0 {
            strippedParameterCount += removed
        }
        return clean
    }

    public func diagnostics() -> PrivacyDiagnostics {
        PrivacyDiagnostics(
            trackedParametersStripped: strippedParameterCount,
            blockedPopups: blockedPopupCount,
            disposableSessionsActive: disposableTabIDs.count
        )
    }

    public func resetCounters() {
        strippedParameterCount = 0
        blockedPopupCount = 0
    }

    public nonisolated static func stripTrackingParameters(from url: URL) -> (url: URL, removedCount: Int) {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems, !items.isEmpty else {
            return (url, 0)
        }
        let filtered = items.filter { !trackingParameterNames.contains($0.name.lowercased()) }
        let removed = items.count - filtered.count
        guard removed > 0 else { return (url, 0) }
        components.queryItems = filtered.isEmpty ? nil : filtered
        return (components.url ?? url, removed)
    }
}
