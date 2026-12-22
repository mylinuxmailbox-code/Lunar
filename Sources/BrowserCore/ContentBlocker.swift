import Foundation
import Shared
import WebKit

/// Native WebKit content blocker using `WKContentRuleListStore` with persistent lookup
/// before falling back to compilation.
@MainActor
public final class ContentBlocker {
    public static let ruleListIdentifier = "com.lunar.content-blocker.v1"

    public static let starterRulesJSON: String = """
    [
        {
            "trigger": {
                "url-filter": ".*",
                "if-domain": [
                    "*doubleclick.net",
                    "*googlesyndication.com",
                    "*googleadservices.com",
                    "*google-analytics.com",
                    "*googletagmanager.com",
                    "*scorecardresearch.com",
                    "*connect.facebook.net",
                    "*hotjar.com",
                    "*mixpanel.com",
                    "*segment.io",
                    "*amplitude.com"
                ]
            },
            "action": {
                "type": "block"
            }
        }
    ]
    """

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
        store.compileContentRuleList(
            forIdentifier: Self.ruleListIdentifier,
            encodedContentRuleList: Self.starterRulesJSON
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
