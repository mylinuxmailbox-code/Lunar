import BrowserCore
import SwiftUI

/// Live-updating Liquid Glass Downloads panel observing `DownloadManager` directly
/// so progress bars, cancellations, and removals always render immediately.
public struct DownloadsPanelView: View {
    @ObservedObject var downloadManager: DownloadManager
    @ObservedObject var uiState: LunarUIState
    let onFolderChanged: ((URL) -> Void)?

    public init(
        downloadManager: DownloadManager,
        uiState: LunarUIState,
        onFolderChanged: ((URL) -> Void)? = nil
    ) {
        self.downloadManager = downloadManager
        self.uiState = uiState
        self.onFolderChanged = onFolderChanged
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Downloads")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Saving to \(downloadManager.destinationDirectory.lastPathComponent)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer()
                ChromeIconButton(systemName: "folder", helpText: "Choose Download Folder…") {
                    if let url = downloadManager.promptChooseDestinationFolder() {
                        onFolderChanged?(url)
                    }
                }
                if !downloadManager.downloads.isEmpty {
                    Button("Clear") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            downloadManager.clearCompleted()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.55))
                }
                ChromeIconButton(systemName: "xmark", helpText: "Close") {
                    uiState.showDownloads = false
                }
            }

            if downloadManager.downloads.isEmpty {
                Text("No downloads yet.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.50))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                ForEach(downloadManager.downloads) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: entry.status == .completed ? "doc" : (entry.status == .cancelled ? "xmark.circle" : "arrow.down.circle"))
                            .font(.system(size: 13))
                            .foregroundStyle(Color.primary.opacity(entry.status == .cancelled ? 0.45 : 0.75))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.filename)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                            if entry.status == .downloading {
                                if entry.totalBytes > 0 {
                                    ProgressView(value: entry.progress)
                                        .controlSize(.small)
                                } else {
                                    ProgressView()
                                        .progressViewStyle(.linear)
                                        .controlSize(.small)
                                }
                                Text(entry.formattedProgressSummary)
                                    .font(.system(size: 10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.primary.opacity(0.55))
                            } else if entry.status == .completed && entry.totalBytes > 0 {
                                Text("Completed · \(DownloadRecord.formatBytes(entry.totalBytes))")
                                    .font(.system(size: 10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.primary.opacity(0.50))
                            } else {
                                Text(entry.errorMessage ?? entry.status.rawValue)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.primary.opacity(0.50))
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        if entry.status == .downloading {
                            ChromeIconButton(systemName: "xmark", helpText: "Cancel Download") {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    downloadManager.cancelDownload(id: entry.id)
                                }
                            }
                        } else {
                            if entry.destinationURL != nil && entry.status == .completed {
                                ChromeIconButton(systemName: "folder", helpText: "Reveal in Finder") {
                                    downloadManager.revealInFinder(id: entry.id)
                                }
                            }
                            ChromeIconButton(systemName: "xmark", helpText: "Remove") {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    downloadManager.removeRecord(id: entry.id)
                                }
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                }
            }
        }
        .padding(16)
        .frame(width: 420)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
