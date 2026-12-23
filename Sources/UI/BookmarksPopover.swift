import BrowserCore
import SwiftUI

/// Lightweight floating Liquid Glass panel for named Bookmark Lists (strictly separate from History).
/// Create a list, pick it, and hit `+` to add the current site to that list.
public struct LunarBookmarksPopover: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var profileManager: LunarProfileManager
    @ObservedObject var uiState: LunarUIState

    public init(
        browserController: BrowserController,
        profileManager: LunarProfileManager,
        uiState: LunarUIState
    ) {
        self.browserController = browserController
        self.profileManager = profileManager
        self.uiState = uiState
    }

    private var activeList: BookmarkList? {
        if let id = uiState.selectedBookmarkListID,
           let match = profileManager.bookmarkLists.first(where: { $0.id == id }) {
            return match
        }
        return profileManager.bookmarkLists.first
    }

    public var body: some View {
        let activeURL = browserController.omniboxText
        let canAddCurrent = activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://")

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Bookmark Lists")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showBookmarks = false
                        uiState.settingsTab = .starred
                        uiState.showSettings = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("Starred")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            // Create new named bookmark list
            HStack(spacing: 6) {
                TextField("New list name…", text: $uiState.newBookmarkListName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .onSubmit { createList() }
                Button("Create") { createList() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.primary.opacity(0.10)))
                    .disabled(uiState.newBookmarkListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(uiState.newBookmarkListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1.0)
            }

            if profileManager.bookmarkLists.isEmpty {
                Text("Create a named list above, then tap + to save sites into it. History is never added automatically.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.50))
                    .padding(.vertical, 6)
            } else {
                // Scrollable named list selector pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(profileManager.bookmarkLists) { list in
                            let selected = activeList?.id == list.id
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    uiState.selectedBookmarkListID = list.id
                                }
                            } label: {
                                Text("\(list.name) (\(list.items.count))")
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(Color.primary.opacity(selected ? 0.96 : 0.60))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Color.primary.opacity(selected ? 0.12 : 0.05)))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete List", role: .destructive) {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                        profileManager.deleteBookmarkList(id: list.id)
                                        if uiState.selectedBookmarkListID == list.id {
                                            uiState.selectedBookmarkListID = profileManager.bookmarkLists.first?.id
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                if let list = activeList {
                    HStack {
                        Text(list.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.85))
                        Spacer()
                        if canAddCurrent {
                            let alreadyInList = list.items.contains(where: { $0.urlString == activeURL })
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    _ = profileManager.addToBookmarkList(
                                        listID: list.id,
                                        urlString: activeURL,
                                        title: browserController.tabManager.activeTab?.title
                                    )
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: alreadyInList ? "checkmark" : "plus")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(alreadyInList ? "Added" : "Add Site")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .foregroundStyle(Color.primary.opacity(0.92))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.primary.opacity(0.10)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if list.items.isEmpty {
                        Text("No sites in \"\(list.name)\" yet.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.48))
                            .padding(.vertical, 6)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 4) {
                                ForEach(list.items) { item in
                                    HStack(spacing: 6) {
                                        Image(systemName: "bookmark")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(Color.primary.opacity(0.55))
                                            .frame(width: 16)
                                        Button {
                                            _ = browserController.openNewTab(urlString: item.urlString, isDisposable: false)
                                            uiState.showBookmarks = false
                                        } label: {
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(item.title)
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundStyle(Color.primary.opacity(0.92))
                                                    .lineLimit(1)
                                                Text(URL(string: item.urlString)?.host ?? item.urlString)
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(Color.primary.opacity(0.45))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                        ChromeIconButton(systemName: "xmark", helpText: "Remove from list") {
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                                profileManager.removeFromBookmarkList(listID: list.id, itemID: item.id)
                                            }
                                        }
                                    }
                                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                                }
                            }
                            .animation(.spring(response: 0.30, dampingFraction: 0.85), value: list.items)
                        }
                        .frame(maxHeight: 240)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 330)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func createList() {
        let name = uiState.newBookmarkListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
            let created = profileManager.createBookmarkList(name: name)
            uiState.selectedBookmarkListID = created.id
            uiState.newBookmarkListName = ""
        }
    }
}
