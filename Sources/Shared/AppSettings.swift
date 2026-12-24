import Foundation

public enum UltrawideMode: String, Codable, CaseIterable, Sendable {
    case nativeAspect = "Native Aspect"
    case smartAutoFill = "Smart Auto-Fill"
    case ultrawideStretch = "Ultrawide Stretch"
}

public enum ScalingMode: String, Codable, CaseIterable, Sendable {
    case off = "Off"
    case metalFXSpatial = "MetalFX Spatial"
    case casOnly = "CAS Sharpen"
}

public enum SharpeningMode: String, Codable, CaseIterable, Sendable {
    case off = "Off"
    case light = "Light"
    case balanced = "Balanced"
    case aggressive = "Aggressive"
    case adaptive = "Adaptive"

    public var defaultCASIntensity: Float {
        switch self {
        case .off: return 0.0
        case .light: return 0.2
        case .balanced: return 0.4
        case .aggressive: return 0.72
        case .adaptive: return 0.48
        }
    }
}

public enum TabLayoutMode: String, Codable, CaseIterable, Sendable {
    case vertical = "Vertical"
    case horizontal = "Horizontal"
}

public enum VerticalTabSide: String, Codable, CaseIterable, Sendable {
    case left = "Left"
    case right = "Right"
}

public enum SearchEngine: String, Codable, CaseIterable, Sendable {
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

    public var homeURL: String {
        switch self {
        case .duckDuckGo: return "https://duckduckgo.com/"
        case .google: return "https://www.google.com/"
        case .bing: return "https://www.bing.com/"
        case .brave: return "https://search.brave.com/"
        case .ecosia: return "https://www.ecosia.org/"
        }
    }
}

public enum AIPersonality: String, Codable, CaseIterable, Sendable {
    case minimal = "Minimal"
    case balanced = "Balanced"
    case proactive = "Proactive"
    case autonomous = "Autonomous"

    public var summary: String {
        switch self {
        case .minimal: return "Manual only; responds only when directly invoked."
        case .balanced: return "Summarizes and suggests safe actions with confirmation."
        case .proactive: return "Offers contextual suggestions; asks before sensitive actions."
        case .autonomous: return "Chains permitted read/nav tools; always enforces tool permissions."
        }
    }
}

public enum OperatingMode: String, Codable, CaseIterable, Sendable {
    case performance = "Performance"
    case balanced = "Balanced"
    case eco = "Eco"
    case lite = "Lite"
    case litePro = "Lite Pro"

    public var maxResidentInactiveTabs: Int {
        switch self {
        case .performance: return 8
        case .balanced: return 4
        case .eco: return 2
        case .lite: return 2
        case .litePro: return 1
        }
    }

    public var allowsBackgroundAI: Bool {
        self == .performance || self == .balanced
    }

    public var isLiteUI: Bool {
        self == .lite || self == .litePro
    }
}

public enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system = "System"
    case dark = "Dark"
    case light = "Light"
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding: Bool
    public var appearanceMode: AppearanceMode
    public var activeThemeID: String
    public var tabLayout: TabLayoutMode
    public var verticalTabSide: VerticalTabSide
    public var isVerticalSidebarExpanded: Bool
    public var searchEngine: SearchEngine
    public var defaultSearchEngineURL: String
    public var aiPersonality: AIPersonality
    public var operatingMode: OperatingMode

    public var isMetalFXEnabled: Bool
    public var scalingMode: ScalingMode
    public var sharpeningMode: SharpeningMode
    public var ultrawideMode: UltrawideMode
    public var casIntensity: Float
    public var isAdaptiveDarkModeEnabled: Bool
    public var isOLEDTrueBlackEnabled: Bool
    public var oledBlackThreshold: Float
    public var preserveMediaInDarkMode: Bool

    public var inactiveTabSuspensionSeconds: TimeInterval
    public var maxResidentInactiveWebViews: Int
    public var maxSnapshotCacheEntries: Int

    public var stripTrackingParameters: Bool
    public var blockAutoplay: Bool
    public var prefetchEnabled: Bool
    public var lowBandwidthMode: Bool
    public var downloadDirectoryPath: String?

    public init(
        hasCompletedOnboarding: Bool = false,
        appearanceMode: AppearanceMode = .system,
        activeThemeID: String = "lunar-midnight",
        tabLayout: TabLayoutMode = .vertical,
        verticalTabSide: VerticalTabSide = .left,
        isVerticalSidebarExpanded: Bool = true,
        searchEngine: SearchEngine = .duckDuckGo,
        defaultSearchEngineURL: String = SearchEngine.duckDuckGo.baseSearchURL,
        aiPersonality: AIPersonality = .balanced,
        operatingMode: OperatingMode = .balanced,
        isMetalFXEnabled: Bool = false,
        scalingMode: ScalingMode = .metalFXSpatial,
        sharpeningMode: SharpeningMode = .balanced,
        ultrawideMode: UltrawideMode = .smartAutoFill,
        casIntensity: Float = 0.35,
        isAdaptiveDarkModeEnabled: Bool = false,
        isOLEDTrueBlackEnabled: Bool = false,
        oledBlackThreshold: Float = 0.09,
        preserveMediaInDarkMode: Bool = true,
        inactiveTabSuspensionSeconds: TimeInterval = 300,
        maxResidentInactiveWebViews: Int = 4,
        maxSnapshotCacheEntries: Int = 12,
        stripTrackingParameters: Bool = true,
        blockAutoplay: Bool = false,
        prefetchEnabled: Bool = true,
        lowBandwidthMode: Bool = false,
        downloadDirectoryPath: String? = nil
    ) {
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.appearanceMode = appearanceMode
        self.activeThemeID = activeThemeID
        self.tabLayout = tabLayout
        self.verticalTabSide = verticalTabSide
        self.isVerticalSidebarExpanded = isVerticalSidebarExpanded
        self.searchEngine = searchEngine
        self.defaultSearchEngineURL = defaultSearchEngineURL
        self.aiPersonality = aiPersonality
        self.operatingMode = operatingMode
        self.isMetalFXEnabled = isMetalFXEnabled
        self.scalingMode = scalingMode
        self.sharpeningMode = sharpeningMode
        self.ultrawideMode = ultrawideMode
        self.casIntensity = casIntensity
        self.isAdaptiveDarkModeEnabled = isAdaptiveDarkModeEnabled
        self.isOLEDTrueBlackEnabled = isOLEDTrueBlackEnabled
        self.oledBlackThreshold = oledBlackThreshold
        self.preserveMediaInDarkMode = preserveMediaInDarkMode
        self.inactiveTabSuspensionSeconds = inactiveTabSuspensionSeconds
        self.maxResidentInactiveWebViews = maxResidentInactiveWebViews
        self.maxSnapshotCacheEntries = maxSnapshotCacheEntries
        self.stripTrackingParameters = stripTrackingParameters
        self.blockAutoplay = blockAutoplay
        self.prefetchEnabled = prefetchEnabled
        self.lowBandwidthMode = lowBandwidthMode
        self.downloadDirectoryPath = downloadDirectoryPath
    }

    public static let `default` = AppSettings()

    public mutating func setSearchEngine(_ engine: SearchEngine) {
        searchEngine = engine
        defaultSearchEngineURL = engine.baseSearchURL
    }

    public func effectiveMaxResidentInactiveTabs(lowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) -> Int {
        if operatingMode == .litePro {
            return 1
        }
        if lowPowerMode || operatingMode == .eco || operatingMode == .lite {
            return min(maxResidentInactiveWebViews, OperatingMode.eco.maxResidentInactiveTabs)
        }
        return max(1, min(maxResidentInactiveWebViews, operatingMode.maxResidentInactiveTabs))
    }

    public func clampedCASIntensity() -> Float {
        min(max(casIntensity, 0.0), 1.0)
    }

    public func clampedOLEDThreshold() -> Float {
        min(max(oledBlackThreshold, 0.0), 0.25)
    }
}

public enum SettingsStore {
    private static let key = "com.lunar.settings.v1"

    public static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return .default
        }
        return decoded
    }

    public static func save(_ settings: AppSettings, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
