import Foundation

public enum WindowsSearchEngine: String, Codable, CaseIterable, Sendable {
    case duckDuckGo = "DuckDuckGo"
    case google = "Google"
    case bing = "Bing"
    case brave = "Brave Search"
    case ecosia = "Ecosia"

    public var baseSearchURL: String {
        switch self {
        case .duckDuckGo: return "https://duckduckgo.com/?q="
        case .google: return "https://www.google.com/search?q="
        case .bing: return "https://www.bing.com/search?q="
        case .brave: return "https://search.brave.com/search?q="
        case .ecosia: return "https://www.ecosia.org/search?q="
        }
    }
}

public enum WindowsTabLayout: String, Codable, CaseIterable, Sendable {
    case vertical = "Vertical"
    case horizontal = "Horizontal"
}

public enum WindowsAccountProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case google = "Google"
    case appleID = "Apple ID"
    case protonMail = "Proton Mail"

    public var id: String { rawValue }

    public var signInURL: String {
        switch self {
        case .google: return "https://accounts.google.com/"
        case .appleID: return "https://account.apple.com/"
        case .protonMail: return "https://account.proton.me/"
        }
    }
}

public struct WindowsAccount: Codable, Equatable, Sendable {
    public let provider: WindowsAccountProvider
    public var label: String
    public var isLinked: Bool

    public init(provider: WindowsAccountProvider, label: String = "", isLinked: Bool = false) {
        self.provider = provider
        self.label = label
        self.isLinked = isLinked
    }
}

public struct WindowsHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var searchQuery: String?
    public var visitCount: Int
    public var timestamp: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        searchQuery: String? = nil,
        visitCount: Int = 1,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.searchQuery = searchQuery
        self.visitCount = visitCount
        self.timestamp = timestamp
    }
}

public struct WindowsBookmarkEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var isStarred: Bool

    public init(id: UUID = UUID(), title: String, urlString: String, isStarred: Bool = false) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.isStarred = isStarred
    }
}

public struct WindowsBookmarkList: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var items: [WindowsBookmarkEntry]

    public init(id: UUID = UUID(), name: String, items: [WindowsBookmarkEntry] = []) {
        self.id = id
        self.name = name
        self.items = items
    }
}

public struct WindowsWebsiteShortcut: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var key: String

    public init(id: UUID = UUID(), title: String, urlString: String, key: String) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.key = String(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().prefix(1))
    }

    public var displayChord: String {
        "Ctrl+Alt+\(key.uppercased())"
    }
}

public struct WindowsProfile: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var displayName: String
    public var accounts: [WindowsAccount]
    public var history: [WindowsHistoryEntry]
    public var bookmarks: [WindowsBookmarkEntry]
    public var bookmarkLists: [WindowsBookmarkList]
    public var websiteShortcuts: [WindowsWebsiteShortcut]

    public init(
        id: UUID = UUID(),
        displayName: String = "Lunar Profile",
        accounts: [WindowsAccount] = WindowsAccountProvider.allCases.map { WindowsAccount(provider: $0) },
        history: [WindowsHistoryEntry] = [],
        bookmarks: [WindowsBookmarkEntry] = [],
        bookmarkLists: [WindowsBookmarkList] = [],
        websiteShortcuts: [WindowsWebsiteShortcut] = []
    ) {
        self.id = id
        self.displayName = displayName
        self.accounts = accounts
        self.history = history
        self.bookmarks = bookmarks
        self.bookmarkLists = bookmarkLists
        self.websiteShortcuts = websiteShortcuts
    }

    public var initials: String {
        let chars = displayName
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(2)
            .compactMap { $0.first.map { String($0).uppercased() } }
        return chars.isEmpty ? "L" : chars.joined()
    }
}

public enum WindowsURLResolver {
    private static let trackingParameters: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "fbclid", "gclid", "mc_cid", "mc_eid", "ref_src"
    ]

    public static func resolveURL(from raw: String, searchEngine: WindowsSearchEngine = .duckDuckGo) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = URL(string: trimmed), let scheme = direct.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return direct
        }
        if !trimmed.contains(" ") && trimmed.contains(".") {
            return URL(string: "https://\(trimmed)")
        }
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "+&=?"))
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? trimmed
        return URL(string: "\(searchEngine.baseSearchURL)\(encoded)")
    }

    public static func stripTrackingParameters(from url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems, !items.isEmpty else {
            return url
        }
        let filtered = items.filter { !trackingParameters.contains($0.name.lowercased()) }
        guard filtered.count != items.count else { return url }
        components.queryItems = filtered.isEmpty ? nil : filtered
        return components.url ?? url
    }
}

private struct WindowsProfilesPayload: Codable {
    var activeProfileID: UUID
    var tabLayout: WindowsTabLayout
    var searchEngine: WindowsSearchEngine
    var profiles: [WindowsProfile]
}

/// Pure-Foundation cross-platform store for Lunar Windows (zero Combine, zero AppKit, zero Metal).
public final class LunarWindowsStore: @unchecked Sendable {
    public static let maxHistoryEntries = 500

    public private(set) var profiles: [WindowsProfile]
    public private(set) var activeProfileID: UUID
    public var tabLayout: WindowsTabLayout
    public var searchEngine: WindowsSearchEngine

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(storageDirectory: URL? = nil) {
        let dir: URL
        if let storageDirectory {
            dir = storageDirectory
        } else {
            #if os(Windows)
            let appData = ProcessInfo.processInfo.environment["APPDATA"] ?? NSTemporaryDirectory()
            dir = URL(fileURLWithPath: appData, isDirectory: true).appendingPathComponent("Lunar", isDirectory: true)
            #else
            dir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".lunar-windows", isDirectory: true)
            #endif
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("profiles.json")

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        if let data = try? Data(contentsOf: fileURL),
           let payload = try? dec.decode(WindowsProfilesPayload.self, from: data),
           !payload.profiles.isEmpty {
            self.profiles = payload.profiles
            self.activeProfileID = payload.profiles.contains(where: { $0.id == payload.activeProfileID })
                ? payload.activeProfileID
                : payload.profiles[0].id
            self.tabLayout = payload.tabLayout
            self.searchEngine = payload.searchEngine
        } else {
            let initial = WindowsProfile()
            self.profiles = [initial]
            self.activeProfileID = initial.id
            self.tabLayout = .vertical
            self.searchEngine = .duckDuckGo
        }
    }

    private var activeIndex: Int {
        profiles.firstIndex(where: { $0.id == activeProfileID }) ?? 0
    }

    public var activeProfile: WindowsProfile {
        profiles[activeIndex]
    }

    @discardableResult
    public func createProfile(displayName: String) -> WindowsProfile {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = WindowsProfile(displayName: trimmed.isEmpty ? "Profile \(profiles.count + 1)" : trimmed)
        profiles.append(profile)
        activeProfileID = profile.id
        save()
        return profile
    }

    public func selectProfile(id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeProfileID = id
        save()
    }

    public func recordVisit(urlString: String, title: String, isStealth: Bool = false) {
        guard !isStealth else { return }
        let idx = activeIndex
        if let existing = profiles[idx].history.firstIndex(where: { $0.urlString == urlString }) {
            var item = profiles[idx].history.remove(at: existing)
            item.visitCount += 1
            item.timestamp = Date()
            item.title = title.isEmpty ? item.title : title
            profiles[idx].history.insert(item, at: 0)
        } else {
            profiles[idx].history.insert(WindowsHistoryEntry(title: title, urlString: urlString), at: 0)
            if profiles[idx].history.count > Self.maxHistoryEntries {
                profiles[idx].history.removeLast(profiles[idx].history.count - Self.maxHistoryEntries)
            }
        }
        save()
    }

    public func clearHistory() {
        profiles[activeIndex].history.removeAll()
        save()
    }

    @discardableResult
    public func createBookmarkList(name: String) -> WindowsBookmarkList {
        let list = WindowsBookmarkList(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        profiles[activeIndex].bookmarkLists.append(list)
        save()
        return list
    }

    public func addToBookmarkList(listID: UUID, urlString: String, title: String) {
        let idx = activeIndex
        guard let listIdx = profiles[idx].bookmarkLists.firstIndex(where: { $0.id == listID }) else { return }
        guard !profiles[idx].bookmarkLists[listIdx].items.contains(where: { $0.urlString == urlString }) else { return }
        profiles[idx].bookmarkLists[listIdx].items.insert(WindowsBookmarkEntry(title: title, urlString: urlString), at: 0)
        save()
    }

    @discardableResult
    public func toggleStar(urlString: String, title: String) -> Bool {
        let idx = activeIndex
        if let bIdx = profiles[idx].bookmarks.firstIndex(where: { $0.urlString == urlString }) {
            profiles[idx].bookmarks[bIdx].isStarred.toggle()
            let nowStarred = profiles[idx].bookmarks[bIdx].isStarred
            save()
            return nowStarred
        }
        profiles[idx].bookmarks.insert(WindowsBookmarkEntry(title: title, urlString: urlString, isStarred: true), at: 0)
        save()
        return true
    }

    @discardableResult
    public func addWebsiteShortcut(title: String, urlString: String, key: String) -> WindowsWebsiteShortcut? {
        let cleanKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanKey.count == 1, let ch = cleanKey.first, ch.isLetter || ch.isNumber else { return nil }
        let idx = activeIndex
        profiles[idx].websiteShortcuts.removeAll { $0.key == cleanKey }
        let shortcut = WindowsWebsiteShortcut(title: title, urlString: urlString, key: cleanKey)
        profiles[idx].websiteShortcuts.append(shortcut)
        save()
        return shortcut
    }

    public func save() {
        let payload = WindowsProfilesPayload(
            activeProfileID: activeProfileID,
            tabLayout: tabLayout,
            searchEngine: searchEngine,
            profiles: profiles
        )
        if let data = try? encoder.encode(payload) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
