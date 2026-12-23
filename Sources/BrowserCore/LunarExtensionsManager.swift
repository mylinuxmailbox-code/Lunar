import AppKit
import Foundation
import WebKit

public struct LunarExtensionEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var version: String
    public var path: String
    public var isEnabled: Bool
    public var lastError: String?

    public init(
        id: UUID = UUID(),
        name: String,
        version: String = "",
        path: String,
        isEnabled: Bool = true,
        lastError: String? = nil
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.path = path
        self.isEnabled = isEnabled
        self.lastError = lastError
    }
}

public struct SafariExtensionEntry: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let hostAppName: String
    public let appURL: URL
}

/// Manages Lunar Extensions built on WebKit's native `WKWebExtensionController` (macOS 15.4+ / 26+).
/// Also scans on-demand for installed Safari Web Extensions on this Mac so users can inspect or open
/// their host apps transparently (macOS prevents third-party apps from loading another app's `.appex` directly).
@MainActor
public final class LunarExtensionsManager: ObservableObject {
    @Published public private(set) var extensions: [LunarExtensionEntry] = []
    @Published public private(set) var installedSafariExtensions: [SafariExtensionEntry] = []
    @Published public var statusMessage: String = ""

    public let webExtensionController: WKWebExtensionController

    private var loadedContexts: [UUID: WKWebExtensionContext] = [:]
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
                    found.append(SafariExtensionEntry(id: bundleID, name: displayName, hostAppName: hostName, appURL: appURL))
                }
            }
        }

        installedSafariExtensions = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func openHostApp(_ entry: SafariExtensionEntry) {
        NSWorkspace.shared.open(entry.appURL)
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
                self.extensions[currentIdx].name = ext.displayName ?? self.extensions[currentIdx].name
                if let ver = ext.displayVersion, !ver.isEmpty {
                    self.extensions[currentIdx].version = ver
                }
                self.extensions[currentIdx].lastError = nil
                self.statusMessage = "Loaded \(self.extensions[currentIdx].name)."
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
        guard let context = loadedContexts.removeValue(forKey: entryID) else { return }
        try? webExtensionController.unload(context)
    }

    private func save() {
        if let data = try? encoder.encode(extensions) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
