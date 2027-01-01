import Foundation
import Shared
import WebKit

/// Native built-in WebKit ad & tracker blocker using `WKContentRuleListStore`
/// (network domain/path blocking + cosmetic `css-display-none` hiding, zero JS overhead).
@MainActor
public final class ContentBlocker {
    public static let ruleListIdentifier = "com.lunar.content-blocker.v3"
    private static let legacyRuleListIdentifier = "com.lunar.content-blocker.v2"

    /// Third-party ad, retargeting, telemetry, and popunder networks.
    public static let blockedDomains: [String] = [
        // Google ads & analytics
        "*doubleclick.net",
        "*googlesyndication.com",
        "*googleadservices.com",
        "*google-analytics.com",
        "*googletagmanager.com",
        "*googletagservices.com",
        "*adservice.google.com",
        "*pagead2.googlesyndication.com",
        // Major ad networks & programmatic SSPs
        "*adnxs.com",
        "*adsrvr.org",
        "*advertising.com",
        "*adform.net",
        "*adroll.com",
        "*amazon-adsystem.com",
        "*criteo.com",
        "*criteo.net",
        "*exoclick.com",
        "*indexww.com",
        "*lijit.com",
        "*media.net",
        "*mgid.com",
        "*moatads.com",
        "*outbrain.com",
        "*pubmatic.com",
        "*quantserve.com",
        "*rubiconproject.com",
        "*revcontent.com",
        "*sharethrough.com",
        "*smartadserver.com",
        "*taboola.com",
        "*tapad.com",
        "*teads.tv",
        "*yieldmo.com",
        "*zedo.com",
        "*33across.com",
        "*casalemedia.com",
        "*openx.net",
        "*popads.net",
        "*popcash.net",
        "*propellerads.com",
        "*adsterra.com",
        "*highperformanceformat.com",
        "*trafficjunky.net",
        // Social pixels & cross-site tracking
        "*connect.facebook.net",
        "*pixel.facebook.com",
        "*ads-twitter.com",
        "*analytics.twitter.com",
        "*snap.licdn.com",
        "*px.ads.linkedin.com",
        "*analytics.tiktok.com",
        "*sc-static.net",
        "*ct.pinterest.com",
        "*bat.bing.com",
        // Analytics, session replay & telemetry
        "*scorecardresearch.com",
        "*hotjar.com",
        "*mixpanel.com",
        "*segment.io",
        "*segment.com",
        "*amplitude.com",
        "*fullstory.com",
        "*mouseflow.com",
        "*clarity.ms",
        "*newrelic.com",
        "*nr-data.net",
        "*bugsnag.com",
        "*chartbeat.com",
        "*chartbeat.net",
        "*omtrdc.net",
        "*demdex.net",
        "*krxd.net",
        "*bluekai.com",
        "*mathtag.com",
        "*eyeota.net",
        "*branch.io",
        "*adjust.com",
        "*appsflyer.com",
        "*onesignal.com"
    ]

    /// Cosmetic selectors hidden natively via WebKit CSS rules (zero MutationObserver / JS cost).
    public static let cosmeticSelectors: [String] = [
        "ins.adsbygoogle",
        ".adsbygoogle",
        "[id^=\"google_ads_iframe\"]",
        "[id^=\"div-gpt-ad\"]",
        "[data-ad-slot]",
        "[data-ad-client]",
        "[data-testid=\"ad-slot\"]",
        ".ad-banner",
        ".ad-container",
        ".ad-wrapper",
        ".ad-unit",
        ".advert-slot",
        ".advertisement",
        ".sponsored-content",
        ".taboola-widget",
        ".outbrain-widget",
        "#masthead-ad",
        "#player-ads",
        "ytd-ad-slot-renderer",
        "ytd-banner-promo-renderer",
        "ytd-in-feed-ad-layout-renderer",
        "ytd-display-ad-renderer",
        "ytd-promoted-sparkles-web-renderer",
        "ytd-statement-banner-renderer"
    ]

    /// Built-in ad & tracker rule list JSON compiled into WebKit's native C++ engine.
    /// Uses `url-filter` (matching the actual request URL, NOT `if-domain` which matches the top-level page).
    public static let rulesJSON: String = {
        var rules: [[String: Any]] = blockedDomains.map { raw in
            let clean = raw.hasPrefix("*") ? String(raw.dropFirst()) : raw
            let escaped = clean.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": [
                    "url-filter": "^https?://([^/]+\\.)?\(escaped)(/|:|$)",
                    "load-type": ["third-party"]
                ],
                "action": ["type": "block"]
            ]
        }
        // Common ad script path segments (third-party only, exact segment boundaries)
        rules.append([
            "trigger": [
                "url-filter": "^https?://[^/]+/(pagead|adserver|popunder|prebid|adsbygoogle)(/|\\?|$)",
                "load-type": ["third-party"]
            ],
            "action": ["type": "block"]
        ])
        // Native cosmetic ad hiding
        rules.append([
            "trigger": [
                "url-filter": ".*"
            ],
            "action": [
                "type": "css-display-none",
                "selector": cosmeticSelectors.joined(separator: ", ")
            ]
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }()

    /// Count of blocked domains + cosmetic selectors bundled in this blocker.
    public static let ruleEntryCount: Int = blockedDomains.count + cosmeticSelectors.count

    private var compiledRuleList: WKContentRuleList?
    private var isLoading = false
    public private(set) var didLoadFromCache: Bool = false

    public var isRuleListLoaded: Bool {
        compiledRuleList != nil
    }

    public init() {}

    /// Warms the content rule list from persistent WebKit storage (or compiles once on cache miss).
    public func preload(completion: (@MainActor () -> Void)? = nil) {
        if compiledRuleList != nil {
            completion?()
            return
        }
        guard !isLoading, let store = WKContentRuleListStore.default() else {
            completion?()
            return
        }
        isLoading = true
        store.lookUpContentRuleList(forIdentifier: Self.ruleListIdentifier) { [weak self] cached, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let cached {
                    self.compiledRuleList = cached
                    self.didLoadFromCache = true
                    self.isLoading = false
                    completion?()
                    return
                }
                self.compileAndCache(in: store, completion: completion)
            }
        }
    }

    public func attach(to controller: WKUserContentController, enabled: Bool) {
        guard enabled else {
            if let compiledRuleList {
                controller.remove(compiledRuleList)
            }
            return
        }
        if let compiledRuleList {
            controller.add(compiledRuleList)
            return
        }
        preload { [weak self, weak controller] in
            if let ruleList = self?.compiledRuleList {
                controller?.add(ruleList)
            }
        }
    }

    private func compileAndCache(in store: WKContentRuleListStore, completion: (@MainActor () -> Void)?) {
        store.removeContentRuleList(forIdentifier: Self.legacyRuleListIdentifier) { _ in }
        store.compileContentRuleList(
            forIdentifier: Self.ruleListIdentifier,
            encodedContentRuleList: Self.rulesJSON
        ) { [weak self] ruleList, error in
            if let error {
                LunarLogger.browser.error("Content blocker compile error: \(error.localizedDescription)")
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.compiledRuleList = ruleList
                self.didLoadFromCache = false
                self.isLoading = false
                completion?()
            }
        }
    }
}
