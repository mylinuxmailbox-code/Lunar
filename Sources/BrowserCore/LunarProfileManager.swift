import Foundation

public enum ConnectedAccountProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case google = "Google"
    case appleID = "Apple ID"
    case protonMail = "Proton Mail"

    public var id: String { rawValue }

    public var signInURL: URL {
        switch self {
        case .google: return URL(string: "https://accounts.google.com/")!
        case .appleID: return URL(string: "https://account.apple.com/")!
        case .protonMail: return URL(string: "https://account.proton.me/")!
        }
    }

    public var manageURL: URL {
        switch self {
        case .google: return URL(string: "https://myaccount.google.com/")!
        case .appleID: return URL(string: "https://account.apple.com/")!
        case .protonMail: return URL(string: "https://mail.proton.me/")!
        }
    }

    public var systemSettingsURL: URL? {
        switch self {
        case .appleID: return URL(string: "x-apple.systempreferences:com.apple.preferences.AppleIDPrefPane")
        case .google, .protonMail: return nil
        }
    }

    public var iconName: String {
        switch self {
        case .google: return "globe"
        case .appleID: return "apple.logo"
        case .protonMail: return "envelope"
        }
    }
}

public struct ConnectedAccount: Codable, Equatable, Identifiable, Sendable {
    public let provider: ConnectedAccountProvider
    public var accountLabel: String
    public var isLinked: Bool
    public var lastOpenedAt: Date?

    public var id: String { provider.rawValue }

    public init(
        provider: ConnectedAccountProvider,
        accountLabel: String = "",
        isLinked: Bool = false,
        lastOpenedAt: Date? = nil
    ) {
        self.provider = provider
        self.accountLabel = accountLabel
        self.isLinked = isLinked
        self.lastOpenedAt = lastOpenedAt
    }
}

public struct HistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var searchQuery: String?
    public var timestamp: Date
    public var visitCount: Int

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        searchQuery: String? = nil,
        timestamp: Date = Date(),
        visitCount: Int = 1
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.searchQuery = searchQuery
        self.timestamp = timestamp
        self.visitCount = visitCount
    }
}

public struct BookmarkEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var isStarred: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        isStarred: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.isStarred = isStarred
        self.createdAt = createdAt
    }
}

public struct BookmarkList: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var items: [BookmarkEntry]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        items: [BookmarkEntry] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.items = items
        self.createdAt = createdAt
    }
}

public struct WebsiteShortcut: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var key: String // Single lowercase letter or digit; triggered with ⌥⌘<key>

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        key: String
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.key = String(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().prefix(1))
    }

    public var displayChord: String {
        "Option+Cmd+\(key.uppercased())"
    }
}

public struct LunarProfileState: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var displayName: String
    public var email: String
    public var accounts: [ConnectedAccount]
    public var history: [HistoryEntry]
    public var bookmarks: [BookmarkEntry]
    public var bookmarkLists: [BookmarkList]
    public var websiteShortcuts: [WebsiteShortcut]

    public init(
        id: UUID = UUID(),
        displayName: String = "Lunar Profile",
        email: String = "",
        accounts: [ConnectedAccount] = ConnectedAccountProvider.allCases.map { ConnectedAccount(provider: $0) },
        history: [HistoryEntry] = [],
        bookmarks: [BookmarkEntry] = [],
        bookmarkLists: [BookmarkList] = [],
        websiteShortcuts: [WebsiteShortcut] = []
    ) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.accounts = accounts
        self.history = history
        self.bookmarks = bookmarks
        self.bookmarkLists = bookmarkLists
        self.websiteShortcuts = websiteShortcuts
    }

    private enum CodingKeys: String, CodingKey {
        case id, displayName, email, accounts, history, bookmarks, bookmarkLists, websiteShortcuts
    }

    // Backwards-compatible decoding for legacy single-profile profile.json files.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "Lunar Profile"
        self.email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        var loadedAccounts = try c.decodeIfPresent([ConnectedAccount].self, forKey: .accounts) ?? []
        for provider in ConnectedAccountProvider.allCases where !loadedAccounts.contains(where: { $0.provider == provider }) {
            loadedAccounts.append(ConnectedAccount(provider: provider))
        }
        self.accounts = loadedAccounts
        self.history = try c.decodeIfPresent([HistoryEntry].self, forKey: .history) ?? []
        self.bookmarks = try c.decodeIfPresent([BookmarkEntry].self, forKey: .bookmarks) ?? []
        self.bookmarkLists = try c.decodeIfPresent([BookmarkList].self, forKey: .bookmarkLists) ?? []
        self.websiteShortcuts = try c.decodeIfPresent([WebsiteShortcut].self, forKey: .websiteShortcuts) ?? []
    }
}

private struct LunarProfilesPayload: Codable {
    var activeProfileID: UUID
    var profiles: [LunarProfileState]
}

/// Manages multiple isolated local Lunar Profiles.
/// Each profile keeps its own Google / Apple ID / Proton Mail account links,
/// bounded search/browsing history, bookmarks, and starred websites.
/// Never stores passwords or OAuth secrets — sign-ins happen natively inside persistent WebKit sessions.
@MainActor
public final class LunarProfileManager: ObservableObject {
    public static let maxHistoryEntries = 500
    public static let maxBookmarksPerProfile = 500

    @Published public private(set) var profiles: [LunarProfileState]
    @Published public private(set) var activeProfileID: UUID

    private let profilesURL: URL
    private let legacyProfileURL: URL
    private let legacyHistoryURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(storageDirectory: URL? = nil) {
        let baseDir: URL
        if let storageDirectory {
            baseDir = storageDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent("Lunar", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.profilesURL = baseDir.appendingPathComponent("profiles.json")
        self.legacyProfileURL = baseDir.appendingPathComponent("profile.json")
        self.legacyHistoryURL = baseDir.appendingPathComponent("history.json")

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        if let data = try? Data(contentsOf: profilesURL),
           let payload = try? dec.decode(LunarProfilesPayload.self, from: data),
           !payload.profiles.isEmpty {
            self.profiles = payload.profiles
            self.activeProfileID = payload.profiles.contains(where: { $0.id == payload.activeProfileID })
                ? payload.activeProfileID
                : payload.profiles[0].id
        } else {
            // Preserve damaged profiles.json instead of silently overwriting user data.
            if FileManager.default.fileExists(atPath: profilesURL.path) {
                let backup = profilesURL.deletingPathExtension().appendingPathExtension("corrupt.json")
                try? FileManager.default.copyItem(at: profilesURL, to: backup)
            }
            // Seamlessly migrate legacy single-profile data if present.
            var initial: LunarProfileState
            if let data = try? Data(contentsOf: legacyProfileURL),
               let loaded = try? dec.decode(LunarProfileState.self, from: data) {
                initial = loaded
            } else {
                initial = LunarProfileState()
            }
            if initial.history.isEmpty,
               let hData = try? Data(contentsOf: legacyHistoryURL),
               let hLoaded = try? dec.decode([HistoryEntry].self, from: hData) {
                initial.history = Array(hLoaded.prefix(Self.maxHistoryEntries))
            }
            self.profiles = [initial]
            self.activeProfileID = initial.id
        }
    }

    // MARK: - Active Profile Computed Views

    private var activeIndex: Int {
        profiles.firstIndex(where: { $0.id == activeProfileID }) ?? 0
    }

    public var profile: LunarProfileState {
        profiles[activeIndex]
    }

    public var history: [HistoryEntry] {
        profile.history
    }

    public var bookmarks: [BookmarkEntry] {
        profile.bookmarks
    }

    public var bookmarkLists: [BookmarkList] {
        profile.bookmarkLists
    }

    public var websiteShortcuts: [WebsiteShortcut] {
        profile.websiteShortcuts
    }

    // MARK: - Per-Profile Website Keyboard Shortcuts (⌥⌘<key>)

    @discardableResult
    public func addWebsiteShortcut(title: String, urlString: String, key: String) -> WebsiteShortcut? {
        let cleanURL = Self.normalizedWebURL(urlString)
        let cleanKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanURL.isEmpty,
              cleanKey.count == 1,
              let first = cleanKey.first,
              first.isLetter || first.isNumber else {
            return nil
        }
        let idx = activeIndex
        let label = Self.resolvedBookmarkTitle(urlString: cleanURL, title: title)
        // Replace any existing shortcut using the same key in this profile.
        profiles[idx].websiteShortcuts.removeAll { $0.key == cleanKey }
        let shortcut = WebsiteShortcut(title: label, urlString: cleanURL, key: cleanKey)
        profiles[idx].websiteShortcuts.append(shortcut)
        save()
        return shortcut
    }

    public func removeWebsiteShortcut(id: UUID) {
        let idx = activeIndex
        profiles[idx].websiteShortcuts.removeAll { $0.id == id }
        save()
    }

    public func websiteShortcut(forKey key: String) -> WebsiteShortcut? {
        let lower = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return nil }
        return profile.websiteShortcuts.first(where: { $0.key == lower })
    }

    // MARK: - Omnibox Suggestions (History + Starred + Bookmark Lists)

    public struct AddressSuggestion: Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let urlString: String
        public let iconName: String
        public let subtitle: String
        public let score: Int
    }

    public func addressSuggestions(for query: String, limit: Int = 6) -> [AddressSuggestion] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var byURL: [String: AddressSuggestion] = [:]

        func consider(title: String, urlString: String, icon: String, baseScore: Int, subtitle: String, searchQuery: String? = nil) {
            let host = URL(string: urlString)?.host ?? urlString
            let tLower = title.lowercased()
            let uLower = urlString.lowercased()
            let sLower = (searchQuery ?? "").lowercased()

            var score = baseScore
            if !q.isEmpty {
                if uLower.hasPrefix(q) || host.lowercased().hasPrefix(q) {
                    score += 120
                } else if tLower.hasPrefix(q) || sLower.hasPrefix(q) {
                    score += 100
                } else if tLower.contains(q) || uLower.contains(q) || sLower.contains(q) {
                    score += 60
                } else {
                    return
                }
            }

            if let existing = byURL[urlString], existing.score >= score {
                return
            }
            byURL[urlString] = AddressSuggestion(
                id: urlString,
                title: title,
                urlString: urlString,
                iconName: icon,
                subtitle: subtitle,
                score: score
            )
        }

        for entry in profile.history {
            let host = URL(string: entry.urlString)?.host ?? entry.urlString
            consider(
                title: entry.title,
                urlString: entry.urlString,
                icon: entry.searchQuery != nil ? "magnifyingglass" : "clock",
                baseScore: 20 + min(entry.visitCount * 4, 40),
                subtitle: entry.searchQuery != nil ? "Search · \(host)" : host,
                searchQuery: entry.searchQuery
            )
        }

        for entry in profile.bookmarks where entry.isStarred {
            let host = URL(string: entry.urlString)?.host ?? entry.urlString
            consider(
                title: entry.title,
                urlString: entry.urlString,
                icon: "star.fill",
                baseScore: 50,
                subtitle: "Starred · \(host)"
            )
        }

        for list in profile.bookmarkLists {
            for entry in list.items {
                let host = URL(string: entry.urlString)?.host ?? entry.urlString
                consider(
                    title: entry.title,
                    urlString: entry.urlString,
                    icon: "bookmark",
                    baseScore: 42,
                    subtitle: "\(list.name) · \(host)"
                )
            }
        }

        return byURL.values
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.title < $1.title }
            .prefix(limit)
            .map { $0 }
    }

    public var starredWebsites: [BookmarkEntry] {
        profile.bookmarks.filter(\.isStarred)
    }

    @discardableResult
    public func createBookmarkList(name: String) -> BookmarkList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = BookmarkList(name: trimmed.isEmpty ? "List \(profile.bookmarkLists.count + 1)" : trimmed)
        let idx = activeIndex
        profiles[idx].bookmarkLists.append(list)
        save()
        return list
    }

    public func deleteBookmarkList(id: UUID) {
        let idx = activeIndex
        profiles[idx].bookmarkLists.removeAll { $0.id == id }
        save()
    }

    @discardableResult
    public func addToBookmarkList(listID: UUID, urlString: String, title: String? = nil) -> BookmarkEntry? {
        let cleanURL = Self.normalizedWebURL(urlString)
        guard !cleanURL.isEmpty else { return nil }
        let idx = activeIndex
        guard let listIdx = profiles[idx].bookmarkLists.firstIndex(where: { $0.id == listID }) else { return nil }
        if let existing = profiles[idx].bookmarkLists[listIdx].items.first(where: { $0.urlString == cleanURL }) {
            return existing
        }
        let label = Self.resolvedBookmarkTitle(urlString: cleanURL, title: title)
        let entry = BookmarkEntry(title: label, urlString: cleanURL, isStarred: false)
        profiles[idx].bookmarkLists[listIdx].items.insert(entry, at: 0)
        save()
        return entry
    }

    public func removeFromBookmarkList(listID: UUID, itemID: UUID) {
        let idx = activeIndex
        guard let listIdx = profiles[idx].bookmarkLists.firstIndex(where: { $0.id == listID }) else { return }
        profiles[idx].bookmarkLists[listIdx].items.removeAll { $0.id == itemID }
        save()
    }

    public var regularBookmarks: [BookmarkEntry] {
        profile.bookmarks.filter { !$0.isStarred }
    }

    public var profileInitials: String {
        Self.initials(for: profile.displayName)
    }

    public nonisolated static func initials(for name: String) -> String {
        let parts = name
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(2)
        let chars = parts.compactMap { $0.first.map { String($0).uppercased() } }
        return chars.isEmpty ? "L" : chars.joined()
    }

    // MARK: - Multi-Profile Management

    @discardableResult
    public func createProfile(displayName: String, email: String = "") -> LunarProfileState {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = LunarProfileState(
            displayName: trimmed.isEmpty ? "Profile \(profiles.count + 1)" : trimmed,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        profiles.append(created)
        activeProfileID = created.id
        save()
        return created
    }

    public func selectProfile(id: UUID) {
        guard profiles.contains(where: { $0.id == id }), activeProfileID != id else { return }
        activeProfileID = id
        save()
    }

    public func deleteProfile(id: UUID) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        if activeProfileID == id {
            activeProfileID = profiles[0].id
        }
        save()
    }

    public func updateProfile(displayName: String, email: String) {
        let idx = activeIndex
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        profiles[idx].displayName = trimmedName.isEmpty ? "Lunar Profile" : trimmedName
        profiles[idx].email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    // MARK: - Per-Profile Connected Accounts

    public func account(for provider: ConnectedAccountProvider) -> ConnectedAccount {
        profile.accounts.first(where: { $0.provider == provider }) ?? ConnectedAccount(provider: provider)
    }

    public func markAccountLinked(_ provider: ConnectedAccountProvider, label: String? = nil) {
        let idx = activeIndex
        if let acctIdx = profiles[idx].accounts.firstIndex(where: { $0.provider == provider }) {
            profiles[idx].accounts[acctIdx].isLinked = true
            profiles[idx].accounts[acctIdx].lastOpenedAt = Date()
            if let label {
                profiles[idx].accounts[acctIdx].accountLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else {
            profiles[idx].accounts.append(
                ConnectedAccount(
                    provider: provider,
                    accountLabel: label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    isLinked: true,
                    lastOpenedAt: Date()
                )
            )
        }
        save()
    }

    public func markAccountUnlinked(_ provider: ConnectedAccountProvider) {
        let idx = activeIndex
        if let acctIdx = profiles[idx].accounts.firstIndex(where: { $0.provider == provider }) {
            profiles[idx].accounts[acctIdx].isLinked = false
            profiles[idx].accounts[acctIdx].accountLabel = ""
            profiles[idx].accounts[acctIdx].lastOpenedAt = nil
            save()
        }
    }

    // MARK: - Per-Profile Bookmarks & Starred Websites

    public func isBookmarked(_ urlString: String) -> Bool {
        let trimmed = Self.normalizedWebURL(urlString)
        guard !trimmed.isEmpty else { return false }
        return profile.bookmarks.contains(where: { $0.urlString == trimmed })
    }

    public func isStarred(_ urlString: String) -> Bool {
        let trimmed = Self.normalizedWebURL(urlString)
        guard !trimmed.isEmpty else { return false }
        return profile.bookmarks.contains(where: { $0.urlString == trimmed && $0.isStarred })
    }

    @discardableResult
    public func addBookmark(urlString: String, title: String? = nil, starred: Bool = false) -> BookmarkEntry? {
        let cleanURL = Self.normalizedWebURL(urlString)
        guard !cleanURL.isEmpty else { return nil }
        let idx = activeIndex
        let label = Self.resolvedBookmarkTitle(urlString: cleanURL, title: title)

        if let existingIdx = profiles[idx].bookmarks.firstIndex(where: { $0.urlString == cleanURL }) {
            profiles[idx].bookmarks[existingIdx].title = label
            if starred { profiles[idx].bookmarks[existingIdx].isStarred = true }
            save()
            return profiles[idx].bookmarks[existingIdx]
        }

        let entry = BookmarkEntry(title: label, urlString: cleanURL, isStarred: starred)
        profiles[idx].bookmarks.insert(entry, at: 0)
        if profiles[idx].bookmarks.count > Self.maxBookmarksPerProfile {
            profiles[idx].bookmarks.removeLast(profiles[idx].bookmarks.count - Self.maxBookmarksPerProfile)
        }
        save()
        return entry
    }

    /// Toggles starred state for a website (creates a starred bookmark if not yet saved).
    @discardableResult
    public func toggleStar(urlString: String, title: String? = nil) -> Bool {
        let cleanURL = Self.normalizedWebURL(urlString)
        guard !cleanURL.isEmpty else { return false }
        let idx = activeIndex
        if let existingIdx = profiles[idx].bookmarks.firstIndex(where: { $0.urlString == cleanURL }) {
            profiles[idx].bookmarks[existingIdx].isStarred.toggle()
            let nowStarred = profiles[idx].bookmarks[existingIdx].isStarred
            save()
            return nowStarred
        }
        _ = addBookmark(urlString: cleanURL, title: title, starred: true)
        return true
    }

    public func toggleStar(id: UUID) {
        let idx = activeIndex
        guard let bIdx = profiles[idx].bookmarks.firstIndex(where: { $0.id == id }) else { return }
        profiles[idx].bookmarks[bIdx].isStarred.toggle()
        save()
    }

    public func removeBookmark(id: UUID) {
        let idx = activeIndex
        profiles[idx].bookmarks.removeAll { $0.id == id }
        save()
    }

    public func filteredBookmarks(query: String, starredOnly: Bool = false) -> [BookmarkEntry] {
        let source = starredOnly ? starredWebsites : profile.bookmarks
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return source }
        return source.filter { entry in
            entry.title.lowercased().contains(trimmed)
                || entry.urlString.lowercased().contains(trimmed)
        }
    }

    private static func normalizedWebURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed != "about:newtab",
              trimmed != "about:blank",
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return ""
        }
        return trimmed
    }

    private static func resolvedBookmarkTitle(urlString: String, title: String?) -> String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return URL(string: urlString)?.host ?? urlString
    }

    // MARK: - Per-Profile Search & Browsing History

    public func recordVisit(
        urlString: String,
        title: String? = nil,
        searchQuery: String? = nil,
        isStealth: Bool = false
    ) {
        guard !isStealth else { return }
        let trimmed = Self.normalizedWebURL(urlString)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return }

        let cleanTitle: String
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let searchQuery, !searchQuery.isEmpty {
            cleanTitle = searchQuery
        } else {
            cleanTitle = url.host ?? trimmed
        }

        let idx = activeIndex
        if let firstIdx = profiles[idx].history.firstIndex(where: { $0.urlString == trimmed }) {
            var existing = profiles[idx].history.remove(at: firstIdx)
            existing.visitCount += 1
            existing.timestamp = Date()
            if !cleanTitle.isEmpty {
                existing.title = cleanTitle
            }
            if let searchQuery, !searchQuery.isEmpty {
                existing.searchQuery = searchQuery
            }
            profiles[idx].history.insert(existing, at: 0)
        } else {
            profiles[idx].history.insert(
                HistoryEntry(
                    title: cleanTitle,
                    urlString: trimmed,
                    searchQuery: searchQuery
                ),
                at: 0
            )
            if profiles[idx].history.count > Self.maxHistoryEntries {
                profiles[idx].history.removeLast(profiles[idx].history.count - Self.maxHistoryEntries)
            }
        }
        save()
    }

    public func updateHistoryTitle(urlString: String, title: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let idx = activeIndex
        guard !trimmedTitle.isEmpty,
              let hIdx = profiles[idx].history.firstIndex(where: { $0.urlString == urlString }),
              profiles[idx].history[hIdx].title != trimmedTitle else {
            return
        }
        profiles[idx].history[hIdx].title = trimmedTitle
        save()
    }

    public func filteredHistory(query: String) -> [HistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return profile.history }
        return profile.history.filter { entry in
            entry.title.lowercased().contains(trimmed)
                || entry.urlString.lowercased().contains(trimmed)
                || (entry.searchQuery?.lowercased().contains(trimmed) ?? false)
        }
    }

    public func removeHistoryEntry(id: UUID) {
        let idx = activeIndex
        profiles[idx].history.removeAll { $0.id == id }
        save()
    }

    public func clearHistory() {
        let idx = activeIndex
        profiles[idx].history.removeAll()
        save()
    }

    /// Extracts a readable search query when navigating via known search engines.
    public nonisolated static func extractSearchQuery(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased(),
              let items = components.queryItems else {
            return nil
        }
        let knownHosts = ["duckduckgo.com", "google.com", "bing.com", "search.brave.com", "ecosia.org"]
        guard knownHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) else {
            return nil
        }
        let value = items.first(where: { $0.name == "q" })?.value?
            .replacingOccurrences(of: "+", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    // MARK: - Persistence

    private func save() {
        let payload = LunarProfilesPayload(activeProfileID: activeProfileID, profiles: profiles)
        if let data = try? encoder.encode(payload) {
            try? data.write(to: profilesURL, options: .atomic)
        }
    }
}
