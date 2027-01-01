import AppKit
import Foundation
import WebKit

public struct LunarExtensionEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var version: String
    public var path: String
    public var isEnabled: Bool
    public var isPinned: Bool
    public var lastError: String?
    public var unsupportedPermissions: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        version: String = "",
        path: String,
        isEnabled: Bool = true,
        isPinned: Bool = false,
        lastError: String? = nil,
        unsupportedPermissions: [String] = []
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.path = path
        self.isEnabled = isEnabled
        self.isPinned = isPinned
        self.lastError = lastError
        self.unsupportedPermissions = unsupportedPermissions
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, version, path, isEnabled, isPinned, lastError, unsupportedPermissions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        self.path = try c.decode(String.self, forKey: .path)
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.lastError = try c.decodeIfPresent(String.self, forKey: .lastError)
        self.unsupportedPermissions = try c.decodeIfPresent([String].self, forKey: .unsupportedPermissions) ?? []
    }
}

public struct SafariExtensionEntry: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let hostAppName: String
    public let appURL: URL
    public let resourcesURL: URL?
    public let hasManifest: Bool

    public init(
        id: String,
        name: String,
        hostAppName: String,
        appURL: URL,
        resourcesURL: URL? = nil,
        hasManifest: Bool = false
    ) {
        self.id = id
        self.name = name
        self.hostAppName = hostAppName
        self.appURL = appURL
        self.resourcesURL = resourcesURL
        self.hasManifest = hasManifest
    }
}

/// Manages Lunar Extensions built on WebKit's native `WKWebExtensionController` (macOS 15.4+ / 26+).
/// Also scans on-demand for installed Safari Web Extensions on this Mac so users can inspect or open
/// their host apps transparently (macOS prevents third-party apps from loading another app's `.appex` directly).
@MainActor
public final class LunarExtensionsManager: NSObject, ObservableObject {
    @Published public private(set) var extensions: [LunarExtensionEntry] = []
    @Published public private(set) var installedSafariExtensions: [SafariExtensionEntry] = []
    @Published public var statusMessage: String = ""

    public let webExtensionController: WKWebExtensionController
    /// Invoked when an extension popup clicks a `target="_blank"` / `window.open` link.
    public var onOpenURLInNewTab: ((URL) -> Void)?

    private var loadedContexts: [UUID: WKWebExtensionContext] = [:]
    private var cachedPopupWebViews: [UUID: WKWebView] = [:]
    private let storageURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(storageDirectory: URL? = nil, loadPersistedOnInit: Bool = true) {
        self.webExtensionController = WKWebExtensionController()

        let baseDir: URL
        if let storageDirectory {
            baseDir = storageDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent("Lunar", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.storageURL = baseDir.appendingPathComponent("extensions.json")
        super.init()
        self.webExtensionController.delegate = self

        if let data = try? Data(contentsOf: storageURL),
           let saved = try? decoder.decode([LunarExtensionEntry].self, from: data) {
            self.extensions = saved
        }

        if loadPersistedOnInit {
            reloadPersistedExtensions()
        }
    }

    public func reloadPersistedExtensions() {
        for entry in extensions where entry.isEnabled {
            loadExtension(entryID: entry.id)
        }
    }

    /// Permissions natively implemented by macOS `WKWebExtension` (`WKWebExtensionPermission.h`).
    public static let supportedWebKitPermissions: Set<String> = [
        "activeTab",
        "alarms",
        "clipboardWrite",
        "contextMenus",
        "cookies",
        "declarativeNetRequest",
        "declarativeNetRequestFeedback",
        "declarativeNetRequestWithHostAccess",
        "menus",
        "nativeMessaging",
        "scripting",
        "storage",
        "tabs",
        "unlimitedStorage",
        "webNavigation",
        "webRequest",
    ]

    /// Returns manifest permissions that WebKit's `WKWebExtension` runtime cannot execute.
    public static func detectUnsupportedPermissions(in extensionDirectory: URL) -> [String] {
        let manifestURL = extensionDirectory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let permissions = json["permissions"] as? [String] else {
            return []
        }
        return permissions
            .filter { !$0.contains("://") && !supportedWebKitPermissions.contains($0) }
            .sorted()
    }

    /// Validates that a folder or archive contains a WebExtension `manifest.json` before loading.
    public static func validateExtensionURL(_ url: URL) -> Result<(name: String, version: String), NSError> {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return .failure(NSError(
                domain: "LunarExtensions",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "Extension path does not exist."]
            ))
        }
        guard isDir.boolValue else {
            return .failure(NSError(
                domain: "LunarExtensions",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Select an unpacked extension folder containing manifest.json."]
            ))
        }
        let manifestURL = url.appendingPathComponent("manifest.json")
        guard fm.fileExists(atPath: manifestURL.path),
              let data = try? Data(contentsOf: manifestURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(NSError(
                domain: "LunarExtensions",
                code: 422,
                userInfo: [NSLocalizedDescriptionKey: "No valid manifest.json found in selected folder."]
            ))
        }
        let name = (json["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = (json["version"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return .success((name: (name?.isEmpty == false ? name! : url.lastPathComponent), version: version))
    }

    public func addExtension(at url: URL) {
        let normalized = url.standardizedFileURL
        if extensions.contains(where: { URL(fileURLWithPath: $0.path).standardizedFileURL == normalized }) {
            statusMessage = "Extension already added."
            return
        }

        switch Self.validateExtensionURL(normalized) {
        case .failure(let error):
            statusMessage = error.localizedDescription
        case .success(let meta):
            let entry = LunarExtensionEntry(
                name: meta.name,
                version: meta.version,
                path: normalized.path,
                isEnabled: true
            )
            extensions.append(entry)
            save()
            loadExtension(entryID: entry.id)
        }
    }

    public func setEnabled(_ enabled: Bool, for id: UUID) {
        guard let idx = extensions.firstIndex(where: { $0.id == id }) else { return }
        extensions[idx].isEnabled = enabled
        if enabled {
            loadExtension(entryID: id)
        } else {
            unloadExtension(entryID: id)
            extensions[idx].lastError = nil
        }
        save()
    }

    public var pinnedExtensions: [LunarExtensionEntry] {
        extensions.filter { $0.isPinned && $0.isEnabled }
    }

    public func setPinned(_ pinned: Bool, for id: UUID) {
        guard let idx = extensions.firstIndex(where: { $0.id == id }) else { return }
        extensions[idx].isPinned = pinned
        save()
    }

    /// Returns a cached live popup `WKWebView` for the extension (never resets on SwiftUI re-renders).
    /// Attaches `WKUIDelegate` & `WKNavigationDelegate` so Next buttons, navigation, and `target="_blank"` auth flows work.
    public func popupWebView(for id: UUID) -> WKWebView? {
        if let cached = cachedPopupWebViews[id] {
            return cached
        }
        guard let context = loadedContexts[id] else { return nil }
        let webView: WKWebView
        if let actionPopup = context.action(for: nil)?.popupWebView {
            webView = actionPopup
        } else if let optionsURL = context.optionsPageURL {
            let config = context.webViewConfiguration ?? WKWebViewConfiguration()
            webView = WKWebView(frame: .zero, configuration: config)
            webView.load(URLRequest(url: optionsURL))
        } else {
            return nil
        }
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        cachedPopupWebViews[id] = webView
        return webView
    }

    public func clearCachedPopup(for id: UUID) {
        cachedPopupWebViews.removeValue(forKey: id)
    }

    public func optionsPageURL(for id: UUID) -> URL? {
        loadedContexts[id]?.optionsPageURL
    }

    public func removeExtension(id: UUID) {
        unloadExtension(entryID: id)
        extensions.removeAll { $0.id == id }
        save()
        statusMessage = "Extension removed."
    }

    public func promptAddExtension() {
        let panel = NSOpenPanel()
        panel.title = "Add Lunar WebExtension"
        panel.message = "Choose an unpacked Safari / WebExtension folder containing manifest.json."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            addExtension(at: url)
        }
    }

    /// On-demand scan for installed Safari Web Extensions inside `/Applications` and `~/Applications`.
    public func scanInstalledSafariExtensions() {
        let fm = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
        var found: [SafariExtensionEntry] = []
        var seen = Set<String>()

        for root in roots {
            guard let apps = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for appURL in apps where appURL.pathExtension == "app" {
                let plugInsURL = appURL.appendingPathComponent("Contents/PlugIns", isDirectory: true)
                guard let plugins = try? fm.contentsOfDirectory(
                    at: plugInsURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for plugin in plugins where plugin.pathExtension == "appex" {
                    let plistURL = plugin.appendingPathComponent("Contents/Info.plist")
                    guard let dict = NSDictionary(contentsOf: plistURL),
                          let nsExt = dict["NSExtension"] as? [String: Any],
                          let pointID = nsExt["NSExtensionPointIdentifier"] as? String,
                          pointID == "com.apple.Safari.web-extension" || pointID == "com.apple.Safari.extension" else {
                        continue
                    }
                    let bundleID = (dict["CFBundleIdentifier"] as? String) ?? plugin.path
                    guard seen.insert(bundleID).inserted else { continue }
                    let displayName = (dict["CFBundleDisplayName"] as? String)
                        ?? (dict["CFBundleName"] as? String)
                        ?? plugin.deletingPathExtension().lastPathComponent
                    let hostName = appURL.deletingPathExtension().lastPathComponent
                    let resourcesURL = plugin.appendingPathComponent("Contents/Resources", isDirectory: true)
                    let manifestURL = resourcesURL.appendingPathComponent("manifest.json")
                    let hasManifest = fm.fileExists(atPath: manifestURL.path)
                    found.append(SafariExtensionEntry(
                        id: bundleID,
                        name: displayName,
                        hostAppName: hostName,
                        appURL: appURL,
                        resourcesURL: hasManifest ? resourcesURL : nil,
                        hasManifest: hasManifest
                    ))
                }
            }
        }

        installedSafariExtensions = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func openHostApp(_ entry: SafariExtensionEntry) {
        NSWorkspace.shared.open(entry.appURL)
    }

    public func addSafariExtension(_ entry: SafariExtensionEntry) {
        guard let resourcesURL = entry.resourcesURL else {
            statusMessage = "\(entry.name) does not expose a WebExtension manifest.json."
            return
        }
        addExtension(at: resourcesURL)
    }

    public func openSafariExtensionsAppStore() {
        if let url = URL(string: "https://apps.apple.com/story/id1377753262") {
            NSWorkspace.shared.open(url)
        }
    }

    private func loadExtension(entryID: UUID) {
        guard let idx = extensions.firstIndex(where: { $0.id == entryID }) else { return }
        let entry = extensions[idx]
        let baseURL = URL(fileURLWithPath: entry.path, isDirectory: true)

        guard loadedContexts[entryID] == nil else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let ext = try await WKWebExtension(resourceBaseURL: baseURL)
                guard let currentIdx = self.extensions.firstIndex(where: { $0.id == entryID }) else { return }
                let context = WKWebExtensionContext(for: ext)
                try self.webExtensionController.load(context)
                self.loadedContexts[entryID] = context
                let unsupported = Self.detectUnsupportedPermissions(in: baseURL)
                self.extensions[currentIdx].name = ext.displayName ?? self.extensions[currentIdx].name
                if let ver = ext.displayVersion, !ver.isEmpty {
                    self.extensions[currentIdx].version = ver
                }
                self.extensions[currentIdx].unsupportedPermissions = unsupported
                self.extensions[currentIdx].lastError = nil
                if unsupported.isEmpty {
                    self.statusMessage = "Loaded \(self.extensions[currentIdx].name)."
                } else {
                    self.statusMessage = "Loaded \(self.extensions[currentIdx].name) (unsupported in WebKit: \(unsupported.joined(separator: ", ")))."
                }
                self.save()
            } catch {
                guard let currentIdx = self.extensions.firstIndex(where: { $0.id == entryID }) else { return }
                self.extensions[currentIdx].lastError = error.localizedDescription
                self.statusMessage = "Could not load \(entry.name): \(error.localizedDescription)"
                self.save()
            }
        }
    }

    private func unloadExtension(entryID: UUID) {
        cachedPopupWebViews.removeValue(forKey: entryID)
        guard let context = loadedContexts.removeValue(forKey: entryID) else { return }
        try? webExtensionController.unload(context)
    }

    private func save() {
        if let data = try? encoder.encode(extensions) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}

extension LunarExtensionsManager: WKWebExtensionControllerDelegate {
    private func confirmPermissionPrompt(
        extensionName: String,
        title: String,
        details: [String]
    ) -> Bool {
        let alert = NSAlert()
        alert.messageText = "\(extensionName) — \(title)"
        let listText = details.prefix(12).joined(separator: "\n• ")
        let extra = details.count > 12 ? "\n• …and \(details.count - 12) more" : ""
        alert.informativeText = listText.isEmpty
            ? "This extension is requesting additional browser permissions."
            : "Requested access:\n• \(listText)\(extra)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Deny")
        return alert.runModal() == .alertFirstButtonReturn
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissions permissions: Set<WKWebExtension.Permission>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void
    ) {
        let name = extensionContext.webExtension.displayName ?? "Extension"
        let details = permissions.map(\.rawValue).sorted()
        let allowed = confirmPermissionPrompt(
            extensionName: name,
            title: "Allow Permissions?",
            details: details
        )
        completionHandler(allowed ? permissions : [], nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionToAccess urls: Set<URL>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<URL>, Date?) -> Void
    ) {
        let name = extensionContext.webExtension.displayName ?? "Extension"
        let details = urls.map(\.absoluteString).sorted()
        let allowed = confirmPermissionPrompt(
            extensionName: name,
            title: "Allow Website Access?",
            details: details
        )
        completionHandler(allowed ? urls : [], nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void
    ) {
        let name = extensionContext.webExtension.displayName ?? "Extension"
        let details = matchPatterns.map(\.string).sorted()
        let allowed = confirmPermissionPrompt(
            extensionName: name,
            title: "Allow Website Access?",
            details: details
        )
        completionHandler(allowed ? matchPatterns : [], nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        openNewTabUsing configuration: WKWebExtension.TabConfiguration,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionTab)?, Error?) -> Void
    ) {
        if let url = configuration.url {
            if let onOpenURLInNewTab {
                onOpenURLInNewTab(url)
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        completionHandler(nil, nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        openOptionsPageFor extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Error?) -> Void
    ) {
        if let optionsURL = extensionContext.optionsPageURL {
            if let onOpenURLInNewTab {
                onOpenURLInNewTab(optionsURL)
            } else {
                NSWorkspace.shared.open(optionsURL)
            }
            completionHandler(nil)
        } else {
            completionHandler(nil)
        }
    }
}

extension LunarExtensionsManager: WKNavigationDelegate, WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        decisionHandler(.allow)
    }

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard navigationAction.targetFrame == nil,
              let url = navigationAction.request.url else {
            return nil
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" {
            if let onOpenURLInNewTab {
                onOpenURLInNewTab(url)
            } else {
                NSWorkspace.shared.open(url)
            }
        } else {
            NSWorkspace.shared.open(url)
        }
        return nil
    }
}
