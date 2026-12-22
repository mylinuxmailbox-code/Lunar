import AppKit
import Foundation
import SwiftUI
import ThemeEngine

public struct DownloadEntry: Identifiable, Equatable, Sendable {
    public enum Status: String, Sendable {
        case downloading = "Downloading"
        case completed = "Completed"
        case failed = "Failed"
    }

    public let id: UUID
    public let filename: String
    public let sourceURL: URL
    public let destinationURL: URL?
    public var status: Status
    public var timestamp: Date

    public init(
        id: UUID = UUID(),
        filename: String,
        sourceURL: URL,
        destinationURL: URL? = nil,
        status: Status = .completed,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.filename = filename
        self.sourceURL = sourceURL
        self.destinationURL = destinationURL
        self.status = status
        self.timestamp = timestamp
    }
}

@MainActor
public final class DownloadsStore: ObservableObject {
    @Published public var entries: [DownloadEntry] = []

    public init() {}

    public func add(_ entry: DownloadEntry) {
        entries.insert(entry, at: 0)
    }

    public func clearCompleted() {
        entries.removeAll { $0.status == .completed }
    }
}

public struct DownloadsPopoverView: View {
    @ObservedObject var store: DownloadsStore
    let tokens: LunarThemeTokens

    public init(store: DownloadsStore, tokens: LunarThemeTokens) {
        self.store = store
        self.tokens = tokens
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LunarDesign.Spacing.md) {
            HStack {
                Text("Downloads")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                Spacer()
                if !store.entries.isEmpty {
                    Button("Clear") { store.clearCompleted() }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                        .buttonStyle(.plain)
                }
            }

            Rectangle()
                .fill(tokens.separator.swiftUIColor)
                .frame(height: 0.8)

            if store.entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 26))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                    Text("No downloads yet")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(tokens.secondaryText.swiftUIColor)
                    Text("Files downloaded in Lunar will appear here.")
                        .font(.system(size: 11))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(store.entries) { item in
                            HStack(spacing: 10) {
                                Image(systemName: item.status == .completed ? "doc.fill" : "arrow.down.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(tokens.accentSecondary.swiftUIColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.filename)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                                        .lineLimit(1)
                                    Text(item.status.rawValue)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                                }
                                Spacer()
                                if let dest = item.destinationURL {
                                    Button {
                                        NSWorkspace.shared.activateFileViewerSelecting([dest])
                                    } label: {
                                        Image(systemName: "folder")
                                            .font(.system(size: 11))
                                            .foregroundStyle(tokens.secondaryText.swiftUIColor)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Show in Finder")
                                }
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                                    .fill(tokens.urlBarBackground.swiftUIColor)
                            )
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(LunarDesign.Spacing.lg)
        .frame(width: 300)
        .background(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                .fill(tokens.elevatedSurface.swiftUIColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(tokens.isDark ? 0.45 : 0.14), radius: 18, y: 8)
    }
}
