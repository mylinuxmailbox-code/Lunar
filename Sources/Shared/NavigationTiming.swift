import Foundation

/// Honest navigation timing snapshot distinguishing app startup, navigation start,
/// response commit, DOMContentLoaded, and load completion.
/// Note: DOMContentLoaded measures HTML parsing completion only and is NOT proof
/// that a page is visually ready or interactive.
public struct NavigationTimingRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let tabID: UUID
    public let urlString: String
    public let appLaunchTimestamp: Date
    public let navigationStartAt: Date
    public var responseStartAt: Date?
    public var domContentLoadedMs: Double?
    public var loadCompleteAt: Date?

    public init(
        id: UUID = UUID(),
        tabID: UUID,
        urlString: String,
        appLaunchTimestamp: Date,
        navigationStartAt: Date = Date()
    ) {
        self.id = id
        self.tabID = tabID
        self.urlString = urlString
        self.appLaunchTimestamp = appLaunchTimestamp
        self.navigationStartAt = navigationStartAt
    }

    public var timeToFirstCommitMs: Double? {
        guard let responseStartAt else { return nil }
        return max(0, responseStartAt.timeIntervalSince(navigationStartAt) * 1000.0)
    }

    public var totalLoadMs: Double? {
        guard let loadCompleteAt else { return nil }
        return max(0, loadCompleteAt.timeIntervalSince(navigationStartAt) * 1000.0)
    }
}

/// Bounded in-memory recorder for navigation timing benchmarks.
@MainActor
public final class NavigationTimingRecorder: ObservableObject {
    public let appLaunchTimestamp: Date
    @Published private(set) public var records: [NavigationTimingRecord] = []
    private let maxRecords = 50
    private var inFlight: [UUID: NavigationTimingRecord] = [:]

    public init(appLaunchTimestamp: Date = Date()) {
        self.appLaunchTimestamp = appLaunchTimestamp
    }

    public func markNavigationStart(tabID: UUID, urlString: String, at date: Date = Date()) {
        inFlight[tabID] = NavigationTimingRecord(
            tabID: tabID,
            urlString: urlString,
            appLaunchTimestamp: appLaunchTimestamp,
            navigationStartAt: date
        )
    }

    public func markResponseCommitted(tabID: UUID, at date: Date = Date()) {
        inFlight[tabID]?.responseStartAt = date
    }

    @discardableResult
    public func markLoadFinished(
        tabID: UUID,
        domContentLoadedMs: Double? = nil,
        at date: Date = Date()
    ) -> NavigationTimingRecord? {
        guard var record = inFlight.removeValue(forKey: tabID) else { return nil }
        record.domContentLoadedMs = domContentLoadedMs
        record.loadCompleteAt = date
        records.append(record)
        if records.count > maxRecords {
            records.removeFirst(records.count - maxRecords)
        }
        return record
    }
}
