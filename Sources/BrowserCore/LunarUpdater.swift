import AppKit
import Foundation

public struct LunarReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: String
    public let htmlURL: String
    public let body: String

    public init(tagName: String, version: String, htmlURL: String, body: String) {
        self.tagName = tagName
        self.version = version
        self.htmlURL = htmlURL
        self.body = body
    }
}

public enum LunarUpdateState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(String)
    case available(LunarReleaseInfo)
    case updating(String)
    case missingDependencies([String])
    case failed(String)
}

/// Checks GitHub Releases for newer Lunar versions and updates by cloning & building
/// from source locally (ad-hoc signed on-device, avoiding Gatekeeper quarantine warnings).
@MainActor
public final class LunarUpdater: ObservableObject {
    nonisolated public static let repoURL = "https://github.com/mylinuxmailbox-code/Lunar.git"
    public static let latestReleaseAPI = URL(string: "https://api.github.com/repos/mylinuxmailbox-code/Lunar/releases/latest")!

    @Published public private(set) var state: LunarUpdateState = .idle
    @Published public private(set) var statusMessage: String = ""

    public let currentVersion: String

    public init(currentVersion: String? = nil) {
        if let currentVersion {
            self.currentVersion = currentVersion
        } else {
            let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            self.currentVersion = (bundleVersion?.isEmpty == false) ? bundleVersion! : "1.2"
        }
    }

    /// Normalizes a version string (strips leading `v`/`V` and whitespace).
    public static func normalizeVersion(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = (trimmed.hasPrefix("v") || trimmed.hasPrefix("V"))
            ? String(trimmed.dropFirst())
            : trimmed
        let core = stripped.split(separator: "-", maxSplits: 1).first.map(String.init) ?? stripped
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// Returns true if `remote` is strictly newer than `local`.
    public static func isNewerVersion(_ remote: String, than local: String) -> Bool {
        let r = normalizeVersion(remote)
        let l = normalizeVersion(local)
        let count = max(r.count, l.count)
        for idx in 0..<count {
            let rv = idx < r.count ? r[idx] : 0
            let lv = idx < l.count ? l[idx] : 0
            if rv != lv {
                return rv > lv
            }
        }
        return false
    }

    /// Returns human-readable missing dependencies needed to clone & build Lunar from source.
    public static func missingBuildDependencies() -> [String] {
        var missing: [String] = []
        if findExecutable("git") == nil {
            missing.append("git (run: xcode-select --install)")
        }
        if findExecutable("swift") == nil {
            missing.append("Swift / Xcode Command Line Tools (run: xcode-select --install)")
        }
        if findExecutable("codesign") == nil {
            missing.append("codesign (run: xcode-select --install)")
        }
        return missing
    }

    nonisolated public static func findExecutable(_ name: String) -> String? {
        let fm = FileManager.default
        let candidates = [
            "/usr/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let candidate = "\(dir)/\(name)"
                if fm.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    /// Queries GitHub Releases API; when `promptIfAvailable` is true, presents an NSAlert.
    public func checkForUpdates(promptIfAvailable: Bool = true) {
        guard case .updating = state else {
            state = .checking
            statusMessage = "Checking GitHub releases…"
            Task { @MainActor [weak self] in
                guard let self else { return }
                var request = URLRequest(url: Self.latestReleaseAPI)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.timeoutInterval = 10
                do {
                    let (data, response) = try await URLSession.shared.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        self.state = .failed("Could not reach GitHub Releases.")
                        self.statusMessage = "Could not reach GitHub Releases."
                        return
                    }
                    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let tagName = json["tag_name"] as? String else {
                        self.state = .failed("Invalid release response.")
                        self.statusMessage = "Invalid release response."
                        return
                    }
                    let htmlURL = (json["html_url"] as? String) ?? "https://github.com/mylinuxmailbox-code/Lunar/releases"
                    let body = (json["body"] as? String) ?? ""
                    let info = LunarReleaseInfo(
                        tagName: tagName,
                        version: tagName.trimmingCharacters(in: .whitespacesAndNewlines),
                        htmlURL: htmlURL,
                        body: body
                    )
                    if Self.isNewerVersion(info.version, than: self.currentVersion) {
                        self.state = .available(info)
                        self.statusMessage = "Update available: \(info.tagName) (current: v\(self.currentVersion))"
                        if promptIfAvailable {
                            self.presentUpdatePrompt(for: info)
                        }
                    } else {
                        self.state = .upToDate(self.currentVersion)
                        self.statusMessage = "Lunar v\(self.currentVersion) is up to date."
                    }
                } catch {
                    self.state = .failed(error.localizedDescription)
                    self.statusMessage = "Update check failed: \(error.localizedDescription)"
                }
            }
            return
        }
    }

    public func presentUpdatePrompt(for info: LunarReleaseInfo) {
        let alert = NSAlert()
        alert.messageText = "Update Lunar to \(info.tagName)?"
        alert.informativeText = "Lunar will clone the repository, build from source on your Mac (no Gatekeeper warning), quit, replace the app, and relaunch. Your profiles, history, and bookmarks stay intact."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            installFromSource(release: info)
        }
    }

    public func installFromSource(release: LunarReleaseInfo) {
        let missing = Self.missingBuildDependencies()
        if !missing.isEmpty {
            state = .missingDependencies(missing)
            let msg = "Install these to update Lunar:\n• " + missing.joined(separator: "\n• ")
            statusMessage = msg
            let alert = NSAlert()
            alert.messageText = "Missing Dependencies to Update Lunar"
            alert.informativeText = msg
            alert.alertStyle = .warning
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        state = .updating("Cloning and building \(release.tagName)…")
        statusMessage = "Cloning and building \(release.tagName)…"

        let appBundleURL = Bundle.main.bundleURL
        let targetAppURL = appBundleURL.pathExtension == "app"
            ? appBundleURL
            : URL(fileURLWithPath: "/Applications/Lunar.app", isDirectory: true)
        let pid = ProcessInfo.processInfo.processIdentifier
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let buildRoot = cacheDir.appendingPathComponent("Lunar/update-build-\(UUID().uuidString)", isDirectory: true)

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let fm = FileManager.default
                try fm.createDirectory(at: buildRoot, withIntermediateDirectories: true)

                guard let gitPath = LunarUpdater.findExecutable("git"),
                      let swiftPath = LunarUpdater.findExecutable("swift") else {
                    throw NSError(
                        domain: "LunarUpdater",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Install git and Swift Command Line Tools (xcode-select --install) to update Lunar."]
                    )
                }

                // 1. Clone repo
                let repoDir = buildRoot.appendingPathComponent("Lunar", isDirectory: true)
                let cloneStatus = try Self.runProcess(
                    executable: gitPath,
                    arguments: ["clone", "--depth", "1", "--branch", release.tagName, LunarUpdater.repoURL, repoDir.path],
                    workingDirectory: buildRoot
                )
                if cloneStatus != 0 {
                    // Fallback to default branch if tag isn't a branch ref
                    try? fm.removeItem(at: repoDir)
                    let fallback = try Self.runProcess(
                        executable: gitPath,
                        arguments: ["clone", "--depth", "1", LunarUpdater.repoURL, repoDir.path],
                        workingDirectory: buildRoot
                    )
                    guard fallback == 0 else {
                        throw NSError(
                            domain: "LunarUpdater",
                            code: 2,
                            userInfo: [NSLocalizedDescriptionKey: "Failed to clone Lunar repository."]
                        )
                    }
                }

                // 2. Build release binary
                let buildStatus = try Self.runProcess(
                    executable: swiftPath,
                    arguments: ["build", "-c", "release"],
                    workingDirectory: repoDir
                )
                guard buildStatus == 0 else {
                    throw NSError(
                        domain: "LunarUpdater",
                        code: 3,
                        userInfo: [NSLocalizedDescriptionKey: "swift build -c release failed."]
                    )
                }

                // 3. Package signed Lunar.app
                let packageStatus = try Self.runProcess(
                    executable: "/bin/bash",
                    arguments: [repoDir.appendingPathComponent("Scripts/package.sh").path],
                    workingDirectory: repoDir
                )
                guard packageStatus == 0 else {
                    throw NSError(
                        domain: "LunarUpdater",
                        code: 4,
                        userInfo: [NSLocalizedDescriptionKey: "Packaging Lunar.app failed."]
                    )
                }

                let newAppPath = repoDir.appendingPathComponent("Lunar.app").path
                let scriptURL = buildRoot.appendingPathComponent("apply-update.sh")
                let script = """
                #!/bin/bash
                while kill -0 \(pid) 2>/dev/null; do
                    sleep 0.25
                done
                rm -rf "\(targetAppURL.path)"
                cp -R "\(newAppPath)" "\(targetAppURL.path)"
                touch "\(targetAppURL.path)"
                /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "\(targetAppURL.path)" 2>/dev/null || true
                open "\(targetAppURL.path)"
                rm -rf "\(buildRoot.path)"
                """
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let apply = Process()
                apply.executableURL = URL(fileURLWithPath: "/bin/bash")
                apply.arguments = [scriptURL.path]
                try apply.run()

                await MainActor.run {
                    self?.statusMessage = "Restarting Lunar \(release.tagName)…"
                    NSApp.terminate(nil)
                }
            } catch {
                await MainActor.run {
                    self?.state = .failed(error.localizedDescription)
                    self?.statusMessage = "Update failed: \(error.localizedDescription)"
                    let alert = NSAlert()
                    alert.messageText = "Lunar Update Failed"
                    alert.informativeText = error.localizedDescription
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: "OK")
                    alert.runModal()
                }
            }
        }
    }

    nonisolated private static func runProcess(
        executable: String,
        arguments: [String],
        workingDirectory: URL
    ) throws -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.currentDirectoryURL = workingDirectory
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()
        return proc.terminationStatus
    }
}
