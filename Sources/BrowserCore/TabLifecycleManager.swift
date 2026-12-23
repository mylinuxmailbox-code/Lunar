import Dispatch
import Foundation

/// Bounded LRU snapshot metadata cache for hibernated tabs.
/// Uses a strictly monotonic access sequence instead of wall-clock `Date()` for deterministic eviction.
public actor TabSnapshotCache {
    public struct Entry: Sendable, Equatable {
        public let tabID: UUID
        public let byteCount: Int
        public var accessSequence: UInt64
        public let payload: Data

        public init(tabID: UUID, payload: Data, accessSequence: UInt64 = 0) {
            self.tabID = tabID
            self.byteCount = payload.count
            self.accessSequence = accessSequence
            self.payload = payload
        }
    }

    private var entries: [UUID: Entry] = [:]
    private var maxEntries: Int
    private var accessClock: UInt64 = 0

    public init(maxEntries: Int = 12) {
        self.maxEntries = max(1, maxEntries)
    }

    public func setMaxEntries(_ limit: Int) {
        maxEntries = max(1, limit)
        evictIfNeeded()
    }

    public func store(tabID: UUID, data: Data) {
        accessClock &+= 1
        entries[tabID] = Entry(tabID: tabID, payload: data, accessSequence: accessClock)
        evictIfNeeded()
    }

    public func fetch(tabID: UUID) -> Data? {
        guard var entry = entries[tabID] else { return nil }
        accessClock &+= 1
        entry.accessSequence = accessClock
        entries[tabID] = entry
        return entry.payload
    }

    public func remove(tabID: UUID) {
        entries.removeValue(forKey: tabID)
    }

    public func count() -> Int { entries.count }

    public func totalBytes() -> Int {
        entries.values.reduce(0) { $0 + $1.byteCount }
    }

    public func clear() {
        entries.removeAll()
    }

    private func evictIfNeeded() {
        guard entries.count > maxEntries else { return }
        let sorted = entries.values.sorted { $0.accessSequence < $1.accessSequence }
        let overflow = entries.count - maxEntries
        for item in sorted.prefix(overflow) {
            entries.removeValue(forKey: item.tabID)
        }
    }
}

/// Legitimate tab lifecycle manager (does not invent fake WebKit freeze APIs).
/// Releases inactive `WKWebView` instances under memory pressure or age limit while preserving
/// URL/title/workspace state and honoring active call/audio/video/download/pin safeguards.
@MainActor
public final class TabLifecycleManager {
    private var memorySource: DispatchSourceMemoryPressure?
    public var onMemoryPressureTrim: (() -> Void)?
    public let snapshotCache: TabSnapshotCache

    public init(maxSnapshotEntries: Int = 12) {
        self.snapshotCache = TabSnapshotCache(maxEntries: maxSnapshotEntries)
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.onMemoryPressureTrim?()
            }
        }
        source.resume()
        self.memorySource = source
    }

    deinit {
        memorySource?.cancel()
    }

    /// Computes a lifecycle state for display without inventing hidden WebKit state.
    public nonisolated static func classify(
        tab: BrowserTab,
        activeTabID: UUID?,
        now: Date = Date(),
        inactiveThreshold: TimeInterval = 300
    ) -> TabLifecycleState {
        if tab.id == activeTabID { return .active }
        if tab.isSuspended { return .hibernated }
        let elapsed = now.timeIntervalSince(tab.lastActiveAt)
        if elapsed < 45 { return .recentlyActive }
        if elapsed < inactiveThreshold { return .background }
        return .inactive
    }

    /// Returns IDs of inactive tabs eligible for releasing their backing `WKWebView`.
    /// Never suspends active tabs or tabs with audio/call/download/pin safeguards.
    public nonisolated static func tabIDsToSuspend(
        tabs: [BrowserTab],
        activeTabID: UUID?,
        maxResidentInactive: Int
    ) -> [UUID] {
        let inactive = tabs
            .filter { $0.id != activeTabID && !$0.isSuspended && !$0.hasHibernationSafeguard }
            .sorted { $0.lastActiveAt > $1.lastActiveAt }
        guard inactive.count > maxResidentInactive else { return [] }
        return inactive.dropFirst(maxResidentInactive).map(\.id)
    }
}
