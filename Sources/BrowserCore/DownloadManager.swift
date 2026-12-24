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
    public var bytesPerSecond: Double
    public var etaSeconds: Double?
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
        bytesPerSecond: Double = 0,
        etaSeconds: Double? = nil,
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
        self.bytesPerSecond = bytesPerSecond
        self.etaSeconds = etaSeconds
        self.status = status
        self.errorMessage = errorMessage
        self.createdAt = createdAt
    }

    public var formattedProgressSummary: String {
        let received = max(receivedBytes, 0)
        if totalBytes > 0 {
            let sizeText = "\(Self.formatBytes(received)) / \(Self.formatBytes(totalBytes))"
            if let eta = etaSeconds, eta.isFinite, eta >= 0 {
                return "\(sizeText) · \(Self.formatETA(eta))"
            }
            return sizeText
        }
        return "\(Self.formatBytes(received)) downloaded"
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        let b = Double(max(bytes, 0))
        if b < 1_024 { return "\(Int(b)) B" }
        if b < 1_048_576 { return String(format: "%.0f KB", b / 1_024.0) }
        return String(format: "%.1f MB", b / 1_048_576.0)
    }

    public static func formatETA(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        if s < 60 { return "\(s)s left" }
        let m = s / 60
        let remS = s % 60
        if m < 60 { return "\(m)m \(remS)s left" }
        let h = m / 60
        let remM = m % 60
        return "\(h)h \(remM)m left"
    }
}

/// Native event-driven download manager backed primarily by `URLSessionDownloadDelegate`
/// for guaranteed real-time `didWriteData` byte progress, speed, ETA, and instant cancel.
/// Keeps `WKDownloadDelegate` fallback for `blob:` / `data:` URLs.
@MainActor
public final class DownloadManager: NSObject, ObservableObject {
    @Published public private(set) var downloads: [DownloadRecord] = []
    @Published public var destinationDirectory: URL

    private struct ActiveWKEntry {
        let id: UUID
        let download: WKDownload
    }

    private struct ActiveTaskEntry {
        let id: UUID
        let task: URLSessionDownloadTask
        let suggestedFilename: String
        var lastSampleTime: Date
        var lastSampleBytes: Int64
    }

    private var activeWKDownloads: [ObjectIdentifier: ActiveWKEntry] = [:]
    private var activeTasks: [Int: ActiveTaskEntry] = [:]
    private var resumeDataByID: [UUID: Data] = [:]
    private var urlSession: URLSession!

    public init(destinationDirectory: URL? = nil) {
        let fallback = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.destinationDirectory = destinationDirectory ?? fallback
        super.init()
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    public func uniqueDestinationURL(for suggestedFilename: String) -> URL {
        let safeName = suggestedFilename.isEmpty ? "download" : (suggestedFilename as NSString).lastPathComponent
        let fm = FileManager.default
        let baseURL = destinationDirectory.appendingPathComponent(safeName)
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
        return destinationDirectory.appendingPathComponent("\(UUID().uuidString)-\(safeName)")
    }

    /// Starts a live `URLSessionDownloadTask` forwarding cookies from the active WebKit store.
    /// Guarantees real-time `totalBytesWritten`, `totalBytesExpectedToWrite`, speed, ETA, and instant cancel.
    public func startURLSessionDownload(
        url: URL,
        suggestedFilename: String,
        expectedBytes: Int64 = 0,
        cookies: [HTTPCookie] = [],
        userAgent: String? = nil
    ) {
        let id = UUID()
        let safeName = suggestedFilename.isEmpty ? (url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent) : suggestedFilename
        let record = DownloadRecord(
            id: id,
            filename: safeName,
            sourceURL: url,
            totalBytes: expectedBytes > 0 ? expectedBytes : 0,
            status: .downloading
        )
        downloads.insert(record, at: 0)

        var request = URLRequest(url: url)
        if !cookies.isEmpty {
            let headers = HTTPCookie.requestHeaderFields(with: cookies)
            for (k, v) in headers {
                request.setValue(v, forHTTPHeaderField: k)
            }
        }
        if let userAgent, !userAgent.isEmpty {
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }

        let task = urlSession.downloadTask(with: request)
        activeTasks[task.taskIdentifier] = ActiveTaskEntry(
            id: id,
            task: task,
            suggestedFilename: safeName,
            lastSampleTime: Date(),
            lastSampleBytes: 0
        )
        task.resume()
    }

    /// Fallback for non-HTTP downloads (`blob:`, `data:`).
    public func trackDownload(_ download: WKDownload, suggestedFilename: String, sourceURL: URL) {
        let id = UUID()
        let record = DownloadRecord(id: id, filename: suggestedFilename, sourceURL: sourceURL, status: .downloading)
        downloads.insert(record, at: 0)
        download.delegate = self
        activeWKDownloads[ObjectIdentifier(download)] = ActiveWKEntry(id: id, download: download)
    }

    public func cancelDownload(id: UUID) {
        if let taskKey = activeTasks.first(where: { $0.value.id == id })?.key,
           let entry = activeTasks.removeValue(forKey: taskKey) {
            updateRecord(id: id) {
                $0.status = .cancelled
                $0.etaSeconds = nil
            }
            entry.task.cancel { [weak self] data in
                Task { @MainActor [weak self] in
                    if let data { self?.resumeDataByID[id] = data }
                }
            }
            return
        }
        if let wkKey = activeWKDownloads.first(where: { $0.value.id == id })?.key,
           let entry = activeWKDownloads.removeValue(forKey: wkKey) {
            updateRecord(id: id) {
                $0.status = .cancelled
                $0.etaSeconds = nil
            }
            entry.download.cancel { [weak self] data in
                Task { @MainActor [weak self] in
                    if let data { self?.resumeDataByID[id] = data }
                }
            }
            return
        }
        updateRecord(id: id) { $0.status = .cancelled }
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

    /// Opens native Finder folder picker to change the download destination.
    @discardableResult
    public func promptChooseDestinationFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose Download Folder"
        panel.message = "Select where Lunar should save downloaded files."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = destinationDirectory
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        destinationDirectory = url
        return url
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

// MARK: - URLSessionDownloadDelegate (live real-time bytes, speed, ETA)

extension DownloadManager: URLSessionDownloadDelegate {
    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskID = downloadTask.taskIdentifier
        Task { @MainActor [weak self] in
            guard let self,
                  var entry = self.activeTasks[taskID],
                  let idx = self.downloads.firstIndex(where: { $0.id == entry.id }) else {
                return
            }

            let now = Date()
            let dt = now.timeIntervalSince(entry.lastSampleTime)
            var speed = self.downloads[idx].bytesPerSecond
            if dt >= 0.15 && totalBytesWritten >= entry.lastSampleBytes {
                let instant = Double(totalBytesWritten - entry.lastSampleBytes) / dt
                speed = speed > 0 ? (speed * 0.65 + instant * 0.35) : instant
                entry.lastSampleTime = now
                entry.lastSampleBytes = totalBytesWritten
                self.activeTasks[taskID] = entry
            }

            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : self.downloads[idx].totalBytes
            let fraction: Double = expected > 0
                ? min(max(Double(totalBytesWritten) / Double(expected), 0), 1)
                : 0
            let eta: Double? = (expected > 0 && speed > 1.0)
                ? Double(max(expected - totalBytesWritten, 0)) / speed
                : nil

            self.downloads[idx].receivedBytes = totalBytesWritten
            self.downloads[idx].totalBytes = expected
            self.downloads[idx].progress = fraction
            self.downloads[idx].bytesPerSecond = speed
            self.downloads[idx].etaSeconds = eta
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Move immediately from URLSession's ephemeral temp path before returning.
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("lunar-dl-\(UUID().uuidString)")
        do {
            try FileManager.default.moveItem(at: location, to: tempCopy)
        } catch {
            return
        }
        let suggestedFromResponse = downloadTask.response?.suggestedFilename
        let taskID = downloadTask.taskIdentifier
        Task { @MainActor [weak self] in
            guard let self,
                  let entry = self.activeTasks.removeValue(forKey: taskID) else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            let preferred = (suggestedFromResponse?.isEmpty == false ? suggestedFromResponse! : entry.suggestedFilename)
            let dest = self.uniqueDestinationURL(for: preferred)
            do {
                try FileManager.default.moveItem(at: tempCopy, to: dest)
                let finalSize = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? 0
                self.updateRecord(id: entry.id) {
                    $0.filename = dest.lastPathComponent
                    $0.destinationURL = dest
                    $0.status = .completed
                    $0.progress = 1.0
                    if finalSize > 0 {
                        $0.receivedBytes = finalSize
                        $0.totalBytes = max($0.totalBytes, finalSize)
                    }
                    $0.etaSeconds = nil
                }
            } catch {
                try? FileManager.default.removeItem(at: tempCopy)
                self.updateRecord(id: entry.id) {
                    $0.status = .failed
                    $0.etaSeconds = nil
                    $0.errorMessage = error.localizedDescription
                }
            }
        }
    }

    public nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return
        }
        let taskID = task.taskIdentifier
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, let entry = self.activeTasks.removeValue(forKey: taskID) else { return }
            self.updateRecord(id: entry.id) {
                $0.status = .failed
                $0.etaSeconds = nil
                $0.errorMessage = message
            }
        }
    }
}

// MARK: - WKDownloadDelegate fallback (`blob:` / `data:`)

extension DownloadManager: WKDownloadDelegate {
    public func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping @MainActor @Sendable (URL?) -> Void
    ) {
        let dest = uniqueDestinationURL(for: suggestedFilename)
        if let entry = activeWKDownloads[ObjectIdentifier(download)] {
            let expected = response.expectedContentLength
            updateRecord(id: entry.id) {
                $0.filename = dest.lastPathComponent
                $0.destinationURL = dest
                if expected > 0 { $0.totalBytes = expected }
            }
        }
        completionHandler(dest)
    }

    public func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        guard let entry = activeWKDownloads.removeValue(forKey: key) else { return }
        updateRecord(id: entry.id) {
            $0.status = .completed
            $0.progress = 1.0
            if let dest = $0.destinationURL,
               let size = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value {
                $0.receivedBytes = size
                $0.totalBytes = max($0.totalBytes, size)
            }
            $0.etaSeconds = nil
        }
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        guard let entry = activeWKDownloads.removeValue(forKey: key) else { return }
        if let resumeData { resumeDataByID[entry.id] = resumeData }
        updateRecord(id: entry.id) {
            $0.status = .failed
            $0.etaSeconds = nil
            $0.errorMessage = error.localizedDescription
        }
    }
}
