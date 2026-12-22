import Foundation
import WebKit

public enum TabLifecycleState: String, Codable, Sendable {
    case active = "Active"
    case recentlyActive = "Recently active"
    case background = "Background"
    case inactive = "Inactive"
    case hibernating = "Hibernating"
    case hibernated = "Hibernated"
    case restoring = "Restoring"
}

public struct BrowserTab: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var urlString: String
    public var isLoading: Bool
    public var isSuspended: Bool
    public var lifecycleState: TabLifecycleState
    public var workspace: BrowserProfileKind
    public var lastActiveAt: Date
    public var isDisposable: Bool
    public var isPinned: Bool
    public var isPlayingAudio: Bool
    public var hasActiveCall: Bool
    public var hasActiveDownload: Bool

    public var hasHibernationSafeguard: Bool {
        isPinned || isPlayingAudio || hasActiveCall || hasActiveDownload
    }

    public init(
        id: UUID = UUID(),
        title: String = "New Tab",
        urlString: String = "https://duckduckgo.com/",
        isLoading: Bool = false,
        isSuspended: Bool = false,
        lifecycleState: TabLifecycleState = .active,
        workspace: BrowserProfileKind = .default,
        lastActiveAt: Date = Date(),
        isDisposable: Bool = false,
        isPinned: Bool = false,
        isPlayingAudio: Bool = false,
        hasActiveCall: Bool = false,
        hasActiveDownload: Bool = false
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.isLoading = isLoading
        self.isSuspended = isSuspended
        self.lifecycleState = isSuspended ? .hibernated : lifecycleState
        self.workspace = workspace
        self.lastActiveAt = lastActiveAt
        self.isDisposable = isDisposable
        self.isPinned = isPinned
        self.isPlayingAudio = isPlayingAudio
        self.hasActiveCall = hasActiveCall
        self.hasActiveDownload = hasActiveDownload
    }
}

/// Manages browser tab collection, active selection, reordering, duplication, and lifecycle state.
@MainActor
public final class TabManager: ObservableObject {
    @Published public var tabs: [BrowserTab] = []
    @Published public var activeTabID: UUID?

    public init() {}

    public var activeTab: BrowserTab? {
        tabs.first(where: { $0.id == activeTabID })
    }

    public var hibernatedCount: Int {
        tabs.filter { $0.isSuspended || $0.lifecycleState == .hibernated }.count
    }

    @discardableResult
    public func createTab(
        urlString: String = "https://duckduckgo.com/",
        workspace: BrowserProfileKind,
        isDisposable: Bool = false
    ) -> BrowserTab {
        if let prevID = activeTabID, let prevIdx = tabs.firstIndex(where: { $0.id == prevID }) {
            tabs[prevIdx].lifecycleState = .recentlyActive
        }
        let tab = BrowserTab(
            title: isDisposable ? "Disposable Tab" : "New Tab",
            urlString: urlString,
            isLoading: true,
            lifecycleState: .active,
            workspace: workspace,
            isDisposable: isDisposable
        )
        tabs.append(tab)
        activeTabID = tab.id
        return tab
    }

    @discardableResult
    public func duplicateTab(id: UUID) -> BrowserTab? {
        guard let source = tabs.first(where: { $0.id == id }) else { return nil }
        return createTab(
            urlString: source.urlString,
            workspace: source.workspace,
            isDisposable: source.isDisposable
        )
    }

    public func moveTab(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              tabs.indices.contains(sourceIndex),
              destinationIndex >= 0,
              destinationIndex <= tabs.count else { return }
        let item = tabs.remove(at: sourceIndex)
        let clamped = min(destinationIndex, tabs.count)
        tabs.insert(item, at: clamped)
    }

    public func closeTab(id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: idx)
        if activeTabID == id {
            if !tabs.isEmpty {
                let nextIdx = min(idx, tabs.count - 1)
                let nextID = tabs[nextIdx].id
                activeTabID = nextID
                tabs[nextIdx].lifecycleState = .active
                tabs[nextIdx].lastActiveAt = Date()
            } else {
                activeTabID = nil
            }
        }
    }

    public func selectTab(id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if let prevID = activeTabID, prevID != id, let prevIdx = tabs.firstIndex(where: { $0.id == prevID }) {
            if !tabs[prevIdx].isSuspended {
                tabs[prevIdx].lifecycleState = .recentlyActive
            }
        }
        activeTabID = id
        tabs[idx].lastActiveAt = Date()
        if tabs[idx].isSuspended {
            tabs[idx].lifecycleState = .restoring
            tabs[idx].isSuspended = false
        } else {
            tabs[idx].lifecycleState = .active
        }
    }

    public func updateTab(
        id: UUID,
        title: String? = nil,
        urlString: String? = nil,
        isLoading: Bool? = nil,
        isSuspended: Bool? = nil,
        lifecycleState: TabLifecycleState? = nil
    ) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if let title, !title.isEmpty { tabs[idx].title = title }
        if let urlString, !urlString.isEmpty { tabs[idx].urlString = urlString }
        if let isLoading {
            tabs[idx].isLoading = isLoading
            if !isLoading && tabs[idx].lifecycleState == .restoring {
                tabs[idx].lifecycleState = (id == activeTabID) ? .active : .background
            }
        }
        if let isSuspended {
            tabs[idx].isSuspended = isSuspended
            if isSuspended {
                tabs[idx].lifecycleState = .hibernated
            }
        }
        if let lifecycleState {
            tabs[idx].lifecycleState = lifecycleState
        }
    }

    public func setSafeguard(
        id: UUID,
        isPinned: Bool? = nil,
        isPlayingAudio: Bool? = nil,
        hasActiveCall: Bool? = nil,
        hasActiveDownload: Bool? = nil
    ) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if let isPinned { tabs[idx].isPinned = isPinned }
        if let isPlayingAudio { tabs[idx].isPlayingAudio = isPlayingAudio }
        if let hasActiveCall { tabs[idx].hasActiveCall = hasActiveCall }
        if let hasActiveDownload { tabs[idx].hasActiveDownload = hasActiveDownload }
    }
}
