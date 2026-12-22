import Foundation
import Shared

public struct InstalledTheme: Equatable, Identifiable, Sendable {
    public var id: String { manifest.id }
    public let manifest: ThemeManifest
    public let overrideCSS: String
    public let isBuiltIn: Bool
    public let directoryURL: URL?

    public init(manifest: ThemeManifest, overrideCSS: String, isBuiltIn: Bool, directoryURL: URL? = nil) {
        self.manifest = manifest
        self.overrideCSS = overrideCSS
        self.isBuiltIn = isBuiltIn
        self.directoryURL = directoryURL
    }
}

public final class ThemeInstaller: Sendable {
    public let installRootURL: URL

    public init(installRootURL: URL? = nil) {
        if let installRootURL {
            self.installRootURL = installRootURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.installRootURL = support.appendingPathComponent("Lunar/Themes", isDirectory: true)
        }
    }

    public func install(archiveURL: URL) throws -> InstalledTheme {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("lunar-theme-stage-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }

        let manifest = try ThemeArchive.unpack(archiveURL: archiveURL, destinationDirectory: staging)
        try fm.createDirectory(at: installRootURL, withIntermediateDirectories: true)

        let targetDir = installRootURL.appendingPathComponent(manifest.id, isDirectory: true)
        if fm.fileExists(atPath: targetDir.path) {
            try fm.removeItem(at: targetDir)
        }
        try fm.moveItem(at: staging, to: targetDir)

        let cssURL = targetDir.appendingPathComponent("compiled/override.css")
        let fallbackCSSURL = targetDir.appendingPathComponent("override.css")
        let css = (try? String(contentsOf: cssURL, encoding: .utf8))
            ?? (try? String(contentsOf: fallbackCSSURL, encoding: .utf8))
            ?? ThemeCompiler.buildCSS(manifest: manifest)

        return InstalledTheme(manifest: manifest, overrideCSS: css, isBuiltIn: false, directoryURL: targetDir)
    }

    public func remove(themeID: String) throws {
        let targetDir = installRootURL.appendingPathComponent(themeID, isDirectory: true)
        if FileManager.default.fileExists(atPath: targetDir.path) {
            try FileManager.default.removeItem(at: targetDir)
        }
    }

    public func loadInstalledThemes() -> [InstalledTheme] {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: installRootURL, includingPropertiesForKeys: nil) else {
            return []
        }
        var result: [InstalledTheme] = []
        for dir in dirs {
            let manifestURL = dir.appendingPathComponent("manifest.json")
            guard let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? JSONDecoder().decode(ThemeManifest.self, from: data),
                  (try? manifest.validate()) != nil else {
                continue
            }
            let cssURL = dir.appendingPathComponent("compiled/override.css")
            let fallbackCSSURL = dir.appendingPathComponent("override.css")
            let css = (try? String(contentsOf: cssURL, encoding: .utf8))
                ?? (try? String(contentsOf: fallbackCSSURL, encoding: .utf8))
                ?? ThemeCompiler.buildCSS(manifest: manifest)
            result.append(InstalledTheme(manifest: manifest, overrideCSS: css, isBuiltIn: false, directoryURL: dir))
        }
        return result.sorted { $0.manifest.name < $1.manifest.name }
    }
}
