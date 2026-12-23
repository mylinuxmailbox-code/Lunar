import AppKit
import Foundation
import WebKit

public enum DownloadStatus: String, Codable, Sendable {
    case downloading = "Downloading"
    case paused = "Paused"
    case completed = "Completed"
    case failed = "Failed"
    case cancelled = "Cancelled"
}

public struct DownloadRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var filename: String
    public let sourceURL: URL
    public var destinationURL: URL?
    public var progress: Double
    public var totalBytes: Int64
    public var receivedBytes: Int64
    public var status: DownloadStatus
    public var errorMessage: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        filename: String,
        sourceURL: URL,
        destinationURL: URL? = nil,
        progress: Double = 0,
        totalBytes: Int64 = 0,
        receivedBytes: Int64 = 0,
        status: DownloadStatus = .downloading,
        errorMessage: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.filename = filename
        self.sourceURL = sourceURL
        self.destinationURL = destinationURL
        self.progress = progress
        self.totalBytes = totalBytes
        self.receivedBytes = receivedBytes
        self.status = status
        self.errorMessage = errorMessage
        self.createdAt = createdAt
    }
}

/// Event-driven native `WKDownload` manager (zero polling).
@MainActor
public final class DownloadManager: NSObject, ObservableObject {
    @Published public private(set) var downloads: [DownloadRecord] = []
    @Published public var destinationDirectory: URL

    private var activeDownloads: [ObjectIdentifier: (id: UUID, download: WKDownload, progressObs: NSKeyValueObservation?)] = [:]
    private var resumeDataByID: [UUID: Data] = [:]

    public init(destinationDirectory: URL? = nil) {
        let fallback = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.destinationDirectory = destinationDirectory ?? fallback
        super.init()
    }

    public func uniqueDestinationURL(for suggestedFilename: String) -> URL {
        let fm = FileManager.default
        let baseURL = destinationDirectory.appendingPathComponent(suggestedFilename)
        guard fm.fileExists(atPath: baseURL.path) else { return baseURL }

        let stem = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        for index in 1...999 {
            let candidateName = ext.isEmpty ? "\(stem) (\(index))" : "\(stem) (\(index)).\(ext)"
            let candidate = destinationDirectory.appendingPathComponent(candidateName)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return destinationDirectory.appendingPathComponent("\(UUID().uuidString)-\(suggestedFilename)")
    }

    public func trackDownload(_ download: WKDownload, suggestedFilename: String, sourceURL: URL) {
        let id = UUID()
        let record = DownloadRecord(filename: suggestedFilename, sourceURL: sourceURL, status: .downloading)
        downloads.insert(record, at: 0)
        download.delegate = self

        let obs = download.progress.observe(\.fractionCompleted, options: [.new]) { [weak self, weak download] progress, _ in
            let fraction = progress.fractionCompleted
            let total = progress.totalUnitCount
            let completed = progress.completedUnitCount
            Task { @MainActor [weak self, weak download] in
                guard let self, let download else { return }
                let key = ObjectIdentifier(download)
                guard let entry = self.activeDownloads[key],
                      let idx = self.downloads.firstIndex(where: { $0.id == entry.id }) else { return }
                self.downloads[idx].progress = min(max(fraction, 0), 1)
                self.downloads[idx].totalBytes = total
                self.downloads[idx].receivedBytes = completed
            }
        }
        activeDownloads[ObjectIdentifier(download)] = (id: id, download: download, progressObs: obs)
    }

    public func cancelDownload(id: UUID) {
        guard let pair = activeDownloads.first(where: { $0.value.id == id }) else { return }
        let download = pair.value.download
        download.cancel { [weak self] data in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let data { self.resumeDataByID[id] = data }
                self.activeDownloads.removeValue(forKey: pair.key)
                self.updateRecord(id: id) {
                    $0.status = data != nil ? .paused : .cancelled
                }
            }
        }
    }

    public func removeRecord(id: UUID) {
        resumeDataByID.removeValue(forKey: id)
        downloads.removeAll { $0.id == id }
    }

    public func clearCompleted() {
        downloads.removeAll { $0.status == .completed || $0.status == .cancelled }
    }

    public func openDownloadedFile(id: UUID) {
        guard let url = downloads.first(where: { $0.id == id })?.destinationURL else { return }
        NSWorkspace.shared.open(url)
    }

    public func revealInFinder(id: UUID) {
        guard let url = downloads.first(where: { $0.id == id })?.destinationURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func canResume(id: UUID) -> Bool {
        resumeDataByID[id] != nil
    }

    public func recordSimulated(filename: String, sourceURL: URL, destinationURL: URL? = nil, status: DownloadStatus) -> DownloadRecord {
        let record = DownloadRecord(
            filename: filename,
            sourceURL: sourceURL,
            destinationURL: destinationURL,
            progress: status == .completed ? 1.0 : 0.0,
            status: status
        )
        downloads.insert(record, at: 0)
        return record
    }

    private func updateRecord(id: UUID, _ mutate: (inout DownloadRecord) -> Void) {
        guard let idx = downloads.firstIndex(where: { $0.id == id }) else { return }
        mutate(&downloads[idx])
    }
}

extension DownloadManager: WKDownloadDelegate {
    public func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping @MainActor @Sendable (URL?) -> Void
    ) {
        let dest = uniqueDestinationURL(for: suggestedFilename)
        if let entry = activeDownloads[ObjectIdentifier(download)] {
            updateRecord(id: entry.id) {
                $0.filename = dest.lastPathComponent
                $0.destinationURL = dest
            }
        }
        completionHandler(dest)
    }

    public func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        guard let entry = activeDownloads.removeValue(forKey: key) else { return }
        updateRecord(id: entry.id) {
            $0.status = .completed
            $0.progress = 1.0
        }
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        guard let entry = activeDownloads.removeValue(forKey: key) else { return }
        if let resumeData {
            resumeDataByID[entry.id] = resumeData
        }
        updateRecord(id: entry.id) {
            $0.status = .failed
            $0.errorMessage = error.localizedDescription
        }
    }
}
