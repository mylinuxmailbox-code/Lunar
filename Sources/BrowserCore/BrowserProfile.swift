import Foundation
import WebKit

public enum BrowserProfileKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case `default` = "Default"
    case work = "Work"
    case development = "Development"

    public var id: String { rawValue }

    /// Stable deterministic UUID per workspace profile for `WKWebsiteDataStore(forIdentifier:)`.
    public var storeIdentifier: UUID? {
        switch self {
        case .default: return nil // uses WKWebsiteDataStore.default()
        case .work: return UUID(uuidString: "11111111-2222-3333-4444-555555555501")
        case .development: return UUID(uuidString: "11111111-2222-3333-4444-555555555502")
        }
    }
}

public struct BrowserProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: String { kind.rawValue }
    public let kind: BrowserProfileKind
    public var themeID: String
    public var contentBlockingEnabled: Bool
    public var aiAutomationEnabled: Bool

    public init(
        kind: BrowserProfileKind,
        themeID: String = "lunar-oled-obsidian",
        contentBlockingEnabled: Bool = true,
        aiAutomationEnabled: Bool = true
    ) {
        self.kind = kind
        self.themeID = themeID
        self.contentBlockingEnabled = contentBlockingEnabled
        self.aiAutomationEnabled = aiAutomationEnabled
    }
}
