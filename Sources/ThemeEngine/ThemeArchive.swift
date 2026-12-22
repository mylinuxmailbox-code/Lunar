import Foundation
import Shared

/// Packs and unpacks `.lunartheme` archives safely (and supports legacy `.profaritheme` import)
/// via `/usr/bin/zip` & `/usr/bin/unzip` with path-traversal validation and archive size limits.
public enum ThemeArchive {
    public static let fileExtension = "lunartheme"
    public static let legacyFileExtension = "profaritheme"
    public static let supportedExtensions: Set<String> = [fileExtension, legacyFileExtension]
    public static let utTypeIdentifier = "com.lunar.theme"
    public static let maxArchiveBytes = 10 * 1024 * 1024

    public static func isSupportedArchive(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    public static func validateRelativePath(_ entry: String) throws {
        if entry.hasPrefix("/") || entry.contains("..") || entry.contains("\\") {
            throw LunarError.themeSecurityViolation("Unsafe archive path entry rejected: '\(entry)'.")
        }
    }

    public static func pack(sourceDirectory: URL, outputArchive: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourceDirectory.appendingPathComponent("manifest.json").path) else {
            throw LunarError.themeArchiveInvalid("Missing manifest.json in \(sourceDirectory.path)")
        }

        if fm.fileExists(atPath: outputArchive.path) {
            try fm.removeItem(at: outputArchive)
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        proc.currentDirectoryURL = sourceDirectory
        proc.arguments = ["-r", "-q", outputArchive.path, "."]
        try proc.run()
        proc.waitUntilExit()

        guard proc.terminationStatus == 0, fm.fileExists(atPath: outputArchive.path) else {
            throw LunarError.themeArchiveInvalid("Failed to create .lunartheme archive.")
        }
    }

    public static func unpack(archiveURL: URL, destinationDirectory: URL) throws -> ThemeManifest {
        let fm = FileManager.default
        let attrs = try fm.attributesOfItem(atPath: archiveURL.path)
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size <= maxArchiveBytes else {
            throw LunarError.themeArchiveInvalid("Archive size \(size) bytes is outside allowed bounds.")
        }

        // Inspect archive entries before extracting to block path traversal.
        let listProc = Process()
        let outPipe = Pipe()
        listProc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        listProc.arguments = ["-Z1", archiveURL.path]
        listProc.standardOutput = outPipe
        try listProc.run()
        listProc.waitUntilExit()
        guard listProc.terminationStatus == 0 else {
            throw LunarError.themeArchiveInvalid("Archive listing failed.")
        }
        let listing = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        for entry in listing.split(separator: "\n").map(String.init) {
            try validateRelativePath(entry)
        }

        try fm.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let unzipProc = Process()
        unzipProc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzipProc.arguments = ["-o", "-q", archiveURL.path, "-d", destinationDirectory.path]
        try unzipProc.run()
        unzipProc.waitUntilExit()
        guard unzipProc.terminationStatus == 0 else {
            throw LunarError.themeArchiveInvalid("Failed to extract archive.")
        }

        let manifestURL = destinationDirectory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL) else {
            throw LunarError.themeArchiveInvalid("Extracted archive is missing manifest.json.")
        }
        let manifest = try JSONDecoder().decode(ThemeManifest.self, from: data)
        try manifest.validate()
        return manifest
    }
}
