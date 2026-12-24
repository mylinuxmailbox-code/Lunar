import BrowserCore
import Foundation
import Testing

@Suite("Lunar Profile, Accounts, History & Extensions Tests")
struct ProfileAndExtensionsTests {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("lunar-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Profile updates persist and compute initials")
    @MainActor
    func profilePersistence() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        pm.updateProfile(displayName: "Vihaan G", email: "user@example.com")
        #expect(pm.profileInitials == "VG")

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.profile.displayName == "Vihaan G")
        #expect(reloaded.profile.email == "user@example.com")
    }

    @Test("Connected accounts support Google, Apple ID, and Proton Mail")
    @MainActor
    func accountLinkingLifecycle() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        #expect(ConnectedAccountProvider.allCases.count == 3)

        pm.markAccountLinked(.google, label: "me@gmail.com")
        pm.markAccountLinked(.appleID)
        pm.markAccountLinked(.protonMail, label: "me@proton.me")

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.account(for: .google).isLinked)
        #expect(reloaded.account(for: .google).accountLabel == "me@gmail.com")
        #expect(reloaded.account(for: .appleID).isLinked)
        #expect(reloaded.account(for: .protonMail).isLinked)

        reloaded.markAccountUnlinked(.google)
        #expect(!reloaded.account(for: .google).isLinked)
        #expect(reloaded.account(for: .google).accountLabel.isEmpty)
    }

    @Test("History records, deduplicates, skips Stealth, filters, and clears")
    @MainActor
    func historyLifecycle() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        pm.recordVisit(urlString: "https://apple.com", title: "Apple")
        pm.recordVisit(urlString: "https://duckduckgo.com/?q=lunar+browser", title: "lunar browser", searchQuery: "lunar browser")
        pm.recordVisit(urlString: "https://secret.example", title: "Hidden", isStealth: true)
        pm.recordVisit(urlString: "https://apple.com", title: "Apple")

        #expect(pm.history.count == 2)
        #expect(pm.history[0].urlString == "https://apple.com")
        #expect(pm.history[0].visitCount == 2)
        #expect(pm.filteredHistory(query: "lunar").count == 1)

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.history.count == 2)

        if let firstID = reloaded.history.first?.id {
            reloaded.removeHistoryEntry(id: firstID)
        }
        #expect(reloaded.history.count == 1)

        reloaded.clearHistory()
        #expect(reloaded.history.isEmpty)
    }

    @Test("History extracts search query from known search engines")
    func searchQueryExtraction() {
        let ddg = URL(string: "https://duckduckgo.com/?q=apple+silicon")!
        let google = URL(string: "https://www.google.com/search?q=webkit+extensions")!
        let plain = URL(string: "https://example.com/?q=not-a-search")!

        #expect(LunarProfileManager.extractSearchQuery(from: ddg) == "apple silicon")
        #expect(LunarProfileManager.extractSearchQuery(from: google) == "webkit extensions")
        #expect(LunarProfileManager.extractSearchQuery(from: plain) == nil)
    }

    @Test("History stays strictly capped at maxHistoryEntries")
    @MainActor
    func historyCap() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        for i in 0..<(LunarProfileManager.maxHistoryEntries + 15) {
            pm.recordVisit(urlString: "https://example.com/page-\(i)", title: "Page \(i)")
        }
        #expect(pm.history.count == LunarProfileManager.maxHistoryEntries)
    }

    @Test("Extensions validator rejects missing manifest and accepts valid manifest.json")
    @MainActor
    func extensionValidation() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let invalidDir = dir.appendingPathComponent("empty-ext", isDirectory: true)
        try FileManager.default.createDirectory(at: invalidDir, withIntermediateDirectories: true)
        if case .success = LunarExtensionsManager.validateExtensionURL(invalidDir) {
            Issue.record("Expected validation failure without manifest.json")
        }

        let validDir = dir.appendingPathComponent("valid-ext", isDirectory: true)
        try FileManager.default.createDirectory(at: validDir, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Demo Ext", "version": "1.2.0"}"#
        try manifest.data(using: .utf8)!.write(to: validDir.appendingPathComponent("manifest.json"))

        switch LunarExtensionsManager.validateExtensionURL(validDir) {
        case .success(let meta):
            #expect(meta.name == "Demo Ext")
            #expect(meta.version == "1.2.0")
        case .failure(let err):
            Issue.record("Unexpected validation failure: \(err.localizedDescription)")
        }

        let em = LunarExtensionsManager(storageDirectory: dir, loadPersistedOnInit: false)
        em.addExtension(at: invalidDir)
        #expect(em.extensions.isEmpty)
        #expect(!em.statusMessage.isEmpty)
    }

    @Test("Multiple profiles isolate accounts, history, bookmarks, and starred sites")
    @MainActor
    func multiProfileIsolation() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        pm.updateProfile(displayName: "Prince Arctic", email: "pa@proton.me")
        #expect(pm.profileInitials == "PA")
        pm.markAccountLinked(.protonMail, label: "pa@proton.me")
        pm.recordVisit(urlString: "https://proton.me", title: "Proton")
        _ = pm.toggleStar(urlString: "https://apple.com", title: "Apple")

        let work = pm.createProfile(displayName: "Twisted Nematic", email: "tn@gmail.com")
        #expect(pm.profileInitials == "TN")
        #expect(pm.activeProfileID == work.id)
        #expect(!pm.account(for: .protonMail).isLinked)
        #expect(pm.history.isEmpty)
        #expect(pm.bookmarks.isEmpty)

        pm.markAccountLinked(.google, label: "tn@gmail.com")
        pm.recordVisit(urlString: "https://developer.apple.com", title: "Apple Dev")
        _ = pm.addBookmark(urlString: "https://swift.org", title: "Swift", starred: false)

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.profiles.count == 2)
        #expect(reloaded.profile.displayName == "Twisted Nematic")
        #expect(reloaded.account(for: .google).isLinked)
        #expect(!reloaded.account(for: .protonMail).isLinked)
        #expect(reloaded.history.count == 1)
        #expect(reloaded.bookmarks.count == 1)
        #expect(reloaded.starredWebsites.isEmpty)

        let firstID = reloaded.profiles[0].id
        reloaded.selectProfile(id: firstID)
        #expect(reloaded.profile.displayName == "Prince Arctic")
        #expect(reloaded.account(for: .protonMail).isLinked)
        #expect(reloaded.starredWebsites.count == 1)

        reloaded.deleteProfile(id: work.id)
        #expect(reloaded.profiles.count == 1)
        // Guard against deleting the final profile
        reloaded.deleteProfile(id: firstID)
        #expect(reloaded.profiles.count == 1)
    }

    @Test("Bookmarks and starred websites toggle, filter, remove, and persist")
    @MainActor
    func bookmarksAndStars() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        #expect(pm.toggleStar(urlString: "https://apple.com", title: "Apple") == true)
        #expect(pm.isStarred("https://apple.com"))
        #expect(pm.isBookmarked("https://apple.com"))

        _ = pm.addBookmark(urlString: "https://github.com", title: "GitHub", starred: false)
        #expect(pm.starredWebsites.count == 1)
        #expect(pm.regularBookmarks.count == 1)
        #expect(pm.filteredBookmarks(query: "git").count == 1)
        #expect(pm.filteredBookmarks(query: "git", starredOnly: true).isEmpty)

        #expect(pm.toggleStar(urlString: "https://apple.com", title: "Apple") == false)
        #expect(!pm.isStarred("https://apple.com"))
        #expect(pm.isBookmarked("https://apple.com"))

        if let first = pm.bookmarks.first {
            pm.removeBookmark(id: first.id)
        }
        #expect(pm.bookmarks.count == 1)
    }

    @Test("Legacy single-profile files migrate seamlessly into profiles.json")
    @MainActor
    func legacyProfileMigration() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let legacyProfile = #"{"displayName":"Old User","email":"old@example.com","accounts":[]}"#
        try legacyProfile.data(using: .utf8)!.write(to: dir.appendingPathComponent("profile.json"))
        let legacyHistory = #"[{"id":"11111111-1111-1111-1111-111111111111","title":"Apple","urlString":"https://apple.com","timestamp":"2026-01-01T00:00:00Z","visitCount":3}]"#
        try legacyHistory.data(using: .utf8)!.write(to: dir.appendingPathComponent("history.json"))

        let pm = LunarProfileManager(storageDirectory: dir)
        #expect(pm.profile.displayName == "Old User")
        #expect(pm.history.count == 1)
        #expect(pm.history[0].visitCount == 3)
        #expect(pm.profile.accounts.count == ConnectedAccountProvider.allCases.count)
    }

    @Test("Named bookmark lists stay completely separate from history and persist per profile")
    @MainActor
    func namedBookmarkLists() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        pm.recordVisit(urlString: "https://news.ycombinator.com", title: "HN")
        #expect(pm.bookmarkLists.isEmpty)

        let docs = pm.createBookmarkList(name: "Dev Docs")
        _ = pm.addToBookmarkList(listID: docs.id, urlString: "https://swift.org", title: "Swift")
        _ = pm.addToBookmarkList(listID: docs.id, urlString: "https://swift.org", title: "Swift")
        #expect(pm.bookmarkLists[0].items.count == 1)
        #expect(pm.history.count == 1)

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.bookmarkLists.count == 1)
        #expect(reloaded.bookmarkLists[0].name == "Dev Docs")
        #expect(reloaded.bookmarkLists[0].items.count == 1)

        let itemID = reloaded.bookmarkLists[0].items[0].id
        reloaded.removeFromBookmarkList(listID: docs.id, itemID: itemID)
        #expect(reloaded.bookmarkLists[0].items.isEmpty)

        reloaded.deleteBookmarkList(id: docs.id)
        #expect(reloaded.bookmarkLists.isEmpty)
    }

    @Test("Address suggestions index and rank history, starred sites, and bookmark lists")
    @MainActor
    func addressSuggestionsRanking() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        pm.recordVisit(urlString: "https://developer.apple.com", title: "Apple Developer")
        _ = pm.toggleStar(urlString: "https://apple.com", title: "Apple")
        let docs = pm.createBookmarkList(name: "Docs")
        _ = pm.addToBookmarkList(listID: docs.id, urlString: "https://swift.org", title: "Swift.org")

        let all = pm.addressSuggestions(for: "")
        #expect(all.count == 3)

        let appleOnly = pm.addressSuggestions(for: "apple")
        #expect(appleOnly.count == 2)
        #expect(appleOnly.first?.urlString == "https://apple.com")
    }

    @Test("Website keyboard shortcuts persist per profile and overwrite colliding keys")
    @MainActor
    func websiteShortcutsLifecycle() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let pm = LunarProfileManager(storageDirectory: dir)
        let s1 = pm.addWebsiteShortcut(title: "YouTube", urlString: "https://youtube.com", key: "y")
        #expect(s1?.displayChord == "Option+Cmd+Y")
        #expect(pm.websiteShortcut(forKey: "Y")?.urlString == "https://youtube.com")

        // Replacing same key updates binding cleanly.
        _ = pm.addWebsiteShortcut(title: "Yahoo", urlString: "https://yahoo.com", key: "y")
        #expect(pm.websiteShortcuts.count == 1)
        #expect(pm.websiteShortcut(forKey: "y")?.urlString == "https://yahoo.com")

        let reloaded = LunarProfileManager(storageDirectory: dir)
        #expect(reloaded.websiteShortcuts.count == 1)
        reloaded.removeWebsiteShortcut(id: reloaded.websiteShortcuts[0].id)
        #expect(reloaded.websiteShortcuts.isEmpty)
    }
}
