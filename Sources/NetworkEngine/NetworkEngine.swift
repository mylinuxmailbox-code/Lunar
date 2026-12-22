import Foundation
import Shared

public struct NetworkDiagnostics: Sendable, Equatable {
    public let prefetchEnabled: Bool
    public let lowBandwidthMode: Bool
    public let navigationsInitiated: Int
    public let lastNavigationHost: String?

    public init(
        prefetchEnabled: Bool,
        lowBandwidthMode: Bool,
        navigationsInitiated: Int,
        lastNavigationHost: String?
    ) {
        self.prefetchEnabled = prefetchEnabled
        self.lowBandwidthMode = lowBandwidthMode
        self.navigationsInitiated = navigationsInitiated
        self.lastNavigationHost = lastNavigationHost
    }
}

/// Manages network preferences and lightweight, honest navigation diagnostics.
@MainActor
public final class NetworkEngine: ObservableObject {
    @Published public var prefetchEnabled: Bool
    @Published public var lowBandwidthMode: Bool
    @Published private(set) public var navigationsInitiated: Int = 0
    @Published private(set) public var lastNavigationHost: String?

    public init(prefetchEnabled: Bool = true, lowBandwidthMode: Bool = false) {
        self.prefetchEnabled = prefetchEnabled
        self.lowBandwidthMode = lowBandwidthMode
    }

    public func recordNavigation(to url: URL) {
        navigationsInitiated += 1
        lastNavigationHost = url.host
    }

    public func shouldPrefetch(operatingMode: OperatingMode) -> Bool {
        prefetchEnabled && !lowBandwidthMode && operatingMode != .eco
    }

    public func diagnostics() -> NetworkDiagnostics {
        NetworkDiagnostics(
            prefetchEnabled: prefetchEnabled,
            lowBandwidthMode: lowBandwidthMode,
            navigationsInitiated: navigationsInitiated,
            lastNavigationHost: lastNavigationHost
        )
    }
}
