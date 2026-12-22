import Foundation
import WebKit

/// Manages isolated workspaces (Default, Work, Development), caching exact `WKWebsiteDataStore`
/// instances per profile so WebKit shares processes efficiently without leaking cookies across profiles.
@MainActor
public final class WorkspaceManager: ObservableObject {
    @Published public var profiles: [BrowserProfile]
    @Published private(set) public var activeKind: BrowserProfileKind = .default

    private var storeCache: [BrowserProfileKind: WKWebsiteDataStore] = [:]

    public init() {
        self.profiles = BrowserProfileKind.allCases.map { kind in
            let defaultTheme: String
            switch kind {
            case .default: defaultTheme = "lunar-oled-obsidian"
            case .work: defaultTheme = "nordic-frost"
            case .development: defaultTheme = "tokyo-night-metal"
            }
            return BrowserProfile(kind: kind, themeID: defaultTheme)
        }
    }

    public var activeProfile: BrowserProfile {
        profiles.first(where: { $0.kind == activeKind }) ?? profiles[0]
    }

    public func selectWorkspace(_ kind: BrowserProfileKind) {
        activeKind = kind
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
