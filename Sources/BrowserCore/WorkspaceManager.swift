import Foundation
import WebKit

public struct CustomWorkspace: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public let createdAt: Date

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

/// Manages isolated workspaces (Default, Work, Development + user-created custom workspaces),
/// caching exact `WKWebsiteDataStore` instances per profile so WebKit shares processes efficiently
/// without leaking cookies across profiles.
@MainActor
public final class WorkspaceManager: ObservableObject {
    @Published public var profiles: [BrowserProfile]
    @Published private(set) public var activeKind: BrowserProfileKind = .default
    @Published public private(set) var customWorkspaces: [CustomWorkspace] = []
    @Published public private(set) var activeCustomWorkspaceID: UUID?

    private var storeCache: [BrowserProfileKind: WKWebsiteDataStore] = [:]
    private var customStoreCache: [UUID: WKWebsiteDataStore] = [:]
    private let defaults: UserDefaults
    private static let customKey = "com.lunar.custom-workspaces.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.profiles = BrowserProfileKind.allCases.map { kind in
            let defaultTheme: String
            switch kind {
            case .default: defaultTheme = "lunar-oled-obsidian"
            case .work: defaultTheme = "nordic-frost"
            case .development: defaultTheme = "tokyo-night-metal"
            }
            return BrowserProfile(kind: kind, themeID: defaultTheme)
        }
        if let data = defaults.data(forKey: Self.customKey),
           let decoded = try? JSONDecoder().decode([CustomWorkspace].self, from: data) {
            self.customWorkspaces = decoded
        }
    }

    public var activeProfile: BrowserProfile {
        profiles.first(where: { $0.kind == activeKind }) ?? profiles[0]
    }

    public func selectWorkspace(_ kind: BrowserProfileKind) {
        activeKind = kind
        activeCustomWorkspaceID = nil
    }

    @discardableResult
    public func addCustomWorkspace(name: String) -> CustomWorkspace? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let ws = CustomWorkspace(name: trimmed)
        customWorkspaces.append(ws)
        persistCustomWorkspaces()
        activeCustomWorkspaceID = ws.id
        return ws
    }

    public func selectCustomWorkspace(id: UUID) {
        guard customWorkspaces.contains(where: { $0.id == id }) else { return }
        activeCustomWorkspaceID = id
    }

    public func removeCustomWorkspace(id: UUID) {
        customWorkspaces.removeAll { $0.id == id }
        customStoreCache.removeValue(forKey: id)
        if activeCustomWorkspaceID == id {
            activeCustomWorkspaceID = nil
        }
        persistCustomWorkspaces()
    }

    public func dataStore(forCustomWorkspaceID id: UUID) -> WKWebsiteDataStore {
        if let cached = customStoreCache[id] {
            return cached
        }
        let store = WKWebsiteDataStore(forIdentifier: id)
        customStoreCache[id] = store
        return store
    }

    private func persistCustomWorkspaces() {
        if let data = try? JSONEncoder().encode(customWorkspaces) {
            defaults.set(data, forKey: Self.customKey)
        }
    }

    public func dataStore(for kind: BrowserProfileKind) -> WKWebsiteDataStore {
        if let cached = storeCache[kind] {
            return cached
        }
        let store: WKWebsiteDataStore
        if let uuid = kind.storeIdentifier {
            store = WKWebsiteDataStore(forIdentifier: uuid)
        } else {
            store = .default()
        }
        storeCache[kind] = store
        return store
    }

    public func setContentBlocking(enabled: Bool, for kind: BrowserProfileKind) {
        if let idx = profiles.firstIndex(where: { $0.kind == kind }) {
            profiles[idx].contentBlockingEnabled = enabled
        }
    }

    public func setThemeID(_ themeID: String, for kind: BrowserProfileKind) {
        if let idx = profiles.firstIndex(where: { $0.kind == kind }) {
            profiles[idx].themeID = themeID
        }
    }
}
