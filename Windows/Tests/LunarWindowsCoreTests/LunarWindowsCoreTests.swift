import Foundation
import LunarWindowsCore
import Testing

@Suite("Lunar Windows Core Tests")
struct LunarWindowsCoreTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("lunar-win-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("URL resolver handles direct URLs, domains, search queries, and tracking stripping")
    func urlResolutionAndPrivacy() {
        #expect(WindowsURLResolver.resolveURL(from: "https://apple.com")?.absoluteString == "https://apple.com")
        #expect(WindowsURLResolver.resolveURL(from: "github.com")?.absoluteString == "https://github.com")
        #expect(WindowsURLResolver.resolveURL(from: "lunar browser", searchEngine: .duckDuckGo)?.absoluteString.contains("duckduckgo.com") == true)

        let tracked = URL(string: "https://example.com/page?utm_source=x&fbclid=123&ok=1")!
        #expect(WindowsURLResolver.stripTrackingParameters(from: tracked).absoluteString == "https://example.com/page?ok=1")
    }

    @Test("Multi-profile store isolates history, named bookmark lists, stars, and shortcuts")
    func storeIsolationAndPersistence() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LunarWindowsStore(storageDirectory: dir)
        store.recordVisit(urlString: "https://swift.org", title: "Swift")
        let docs = store.createBookmarkList(name: "Docs")
        store.addToBookmarkList(listID: docs.id, urlString: "https://developer.apple.com", title: "Apple Dev")
        #expect(store.toggleStar(urlString: "https://github.com", title: "GitHub") == true)
        #expect(store.addWebsiteShortcut(title: "YouTube", urlString: "https://youtube.com", key: "y")?.displayChord == "Ctrl+Alt+Y")

        let second = store.createProfile(displayName: "Work Profile")
        #expect(store.activeProfile.initials == "WP")
        #expect(store.activeProfile.history.isEmpty)
        #expect(store.activeProfile.bookmarkLists.isEmpty)
        #expect(store.activeProfile.bookmarks.isEmpty)

        store.tabLayout = .horizontal
        store.save()

        let reloaded = LunarWindowsStore(storageDirectory: dir)
        #expect(reloaded.profiles.count == 2)
        #expect(reloaded.activeProfileID == second.id)
        #expect(reloaded.tabLayout == .horizontal)
    }
}
