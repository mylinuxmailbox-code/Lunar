import BrowserCore
import Shared
import SwiftUI

public enum LunarSettingsTab: String, CaseIterable, Identifiable, Sendable {
    case profile = "Profile"
    case bookmarks = "Bookmarks"
    case starred = "Starred"
    case extensions = "Extensions"
    case general = "General"
    case privacy = "Privacy"
    case modes = "Modes"
    case media = "Metal"
    case actions = "Actions"
    case appearance = "Look"
    public var id: String { rawValue }
}

/// Clean native macOS 26+ Liquid Glass Settings panel (zero AI features).
public struct LunarSettingsView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var profileManager: LunarProfileManager
    @ObservedObject var extensionsManager: LunarExtensionsManager
    @ObservedObject var uiState: LunarUIState

    public init(browserController: BrowserController, uiState: LunarUIState) {
        self.browserController = browserController
        self.profileManager = browserController.profileManager
        self.extensionsManager = browserController.extensionsManager
        self.uiState = uiState
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Settings")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                ChromeIconButton(systemName: "xmark", helpText: "Close Settings") {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        uiState.showSettings = false
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            // Tab selector pills
            HStack(spacing: 4) {
                ForEach(LunarSettingsTab.allCases) { tab in
                    let selected = uiState.settingsTab == tab
                    Button {
                        uiState.settingsTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                            .foregroundStyle(Color.primary.opacity(selected ? 0.95 : 0.55))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Group {
                                    if selected {
                                        Capsule().fill(Color.primary.opacity(0.10))
                                    }
                                }
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    switch uiState.settingsTab {
                    case .profile: profileTab
                    case .bookmarks: bookmarksTab
                    case .starred: starredTab
                    case .extensions: extensionsTab
                    case .general: generalTab
                    case .privacy: privacyTab
                    case .modes: modesTab
                    case .media: mediaTab
                    case .actions: actionsTab
                    case .appearance: appearanceTab
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .frame(maxHeight: 420)
        }
        .frame(width: 680)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var profileTab: some View {
        let pm = profileManager
        let liveInitials = LunarProfileManager.initials(
            for: uiState.profileNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? pm.profile.displayName
                : uiState.profileNameDraft
        )
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader("Profiles")
                Spacer()
                pillButton(uiState.showNewProfileField ? "Cancel" : "+ New Profile") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        uiState.showNewProfileField.toggle()
                        uiState.newProfileNameDraft = ""
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(pm.profiles) { prof in
                        let isActive = prof.id == pm.activeProfileID
                        Button {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                pm.selectProfile(id: prof.id)
                                uiState.profileNameDraft = pm.profile.displayName
                                uiState.profileEmailDraft = pm.profile.email
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(LunarProfileManager.initials(for: prof.displayName))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(Color.primary.opacity(isActive ? 0.14 : 0.08)))
                                Text(prof.displayName)
                                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color.primary.opacity(isActive ? 0.96 : 0.65))
                            .padding(.leading, 4)
                            .padding(.trailing, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(Color.primary.opacity(isActive ? 0.12 : 0.04))
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if pm.profiles.count > 1 {
                                Button("Delete Profile", role: .destructive) {
                                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                        pm.deleteProfile(id: prof.id)
                                        uiState.profileNameDraft = pm.profile.displayName
                                        uiState.profileEmailDraft = pm.profile.email
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if uiState.showNewProfileField {
                HStack(spacing: 8) {
                    TextField("New profile name (e.g. Work, Personal)", text: $uiState.newProfileNameDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
                        .onSubmit {
                            createProfileFromDraft()
                        }
                    pillButton("Create") {
                        createProfileFromDraft()
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }

            sectionHeader("Active Profile")
            HStack(spacing: 12) {
                Text(liveInitials)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.90))
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: liveInitials)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.primary.opacity(0.10)))
                    .id(liveInitials)
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: liveInitials)

                VStack(alignment: .leading, spacing: 6) {
                    TextField("Display name", text: $uiState.profileNameDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
                    TextField("Email label (optional, no password stored)", text: $uiState.profileEmailDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
                }

                pillButton("Save") {
                    pm.updateProfile(displayName: uiState.profileNameDraft, email: uiState.profileEmailDraft)
                }
            }
            .onAppear {
                uiState.profileNameDraft = pm.profile.displayName
                uiState.profileEmailDraft = pm.profile.email
            }

            sectionHeader("Connected Accounts")
            VStack(spacing: 8) {
                ForEach(ConnectedAccountProvider.allCases) { provider in
                    let account = pm.account(for: provider)
                    HStack(spacing: 10) {
                        Image(systemName: provider.iconName)
                            .font(.system(size: 13, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.80))
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(provider.rawValue)
                                .font(.system(size: 12.5, weight: .medium))
                            Text(account.isLinked ? (account.accountLabel.isEmpty ? "Connected in browser session" : account.accountLabel) : "Not connected")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.primary.opacity(0.50))
                        }
                        Spacer()
                        if account.isLinked {
                            pillButton("Unlink") {
                                pm.markAccountUnlinked(provider)
                            }
                        }
                        if provider == .appleID {
                            pillButton("System Settings") {
                                browserController.openAppleIDSystemSettings()
                            }
                        }
                        pillButton(account.isLinked ? "Open" : "Sign In") {
                            pm.markAccountLinked(provider)
                            browserController.openAccountProvider(provider, openManageIfLinked: account.isLinked)
                            uiState.showSettings = false
                        }
                    }
                }
            }

            Text("Lunar never stores passwords. Sign-ins stay inside WebKit's persistent session store.")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.primary.opacity(0.45))

            HStack {
                sectionHeader("Search History (\(pm.history.count))")
                Spacer()
                if !pm.history.isEmpty {
                    pillButton("Clear All") {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            pm.clearHistory()
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.50))
                TextField("Filter history", text: $uiState.historyFilterQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !uiState.historyFilterQuery.isEmpty {
                    Button {
                        uiState.historyFilterQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.40))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))

            let items = pm.filteredHistory(query: uiState.historyFilterQuery)
            if items.isEmpty {
                Text(uiState.historyFilterQuery.isEmpty ? "No browsing history yet. Stealth tabs are never recorded." : "No matching history entries.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .padding(.vertical, 6)
                    .transition(.opacity)
            } else {
                VStack(spacing: 4) {
                    ForEach(items.prefix(40)) { entry in
                        HStack(spacing: 8) {
                            Image(systemName: entry.searchQuery != nil ? "magnifyingglass" : "globe")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.55))
                                .frame(width: 16)
                            Button {
                                _ = browserController.openNewTab(urlString: entry.urlString, isDisposable: false)
                                uiState.showSettings = false
                            } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.title)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.primary.opacity(0.90))
                                        .lineLimit(1)
                                    Text(URL(string: entry.urlString)?.host ?? entry.urlString)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.primary.opacity(0.45))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            if entry.visitCount > 1 {
                                Text("\(entry.visitCount)x")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.primary.opacity(0.40))
                            }
                            ChromeIconButton(systemName: "xmark", helpText: "Remove from history") {
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                    pm.removeHistoryEntry(id: entry.id)
                                }
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                    }
                }
                .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.history)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.history.isEmpty)
    }

    private var bookmarksTab: some View {
        let pm = profileManager
        let filtered = pm.filteredBookmarks(query: uiState.bookmarkFilterQuery)
        let activeURL = browserController.omniboxText
        let canSaveCurrent = activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://")

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeader("Bookmarks (\(pm.bookmarks.count))")
                Spacer()
                if canSaveCurrent {
                    let alreadyBookmarked = pm.isBookmarked(activeURL)
                    pillButton(alreadyBookmarked ? "Bookmarked" : "+ Add This Page") {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            _ = pm.addBookmark(urlString: activeURL, title: browserController.tabManager.activeTab?.title)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.50))
                TextField("Filter bookmarks", text: $uiState.bookmarkFilterQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !uiState.bookmarkFilterQuery.isEmpty {
                    Button {
                        uiState.bookmarkFilterQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.40))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))

            if filtered.isEmpty {
                Text(uiState.bookmarkFilterQuery.isEmpty ? "No bookmarks saved for \(pm.profile.displayName) yet." : "No matching bookmarks.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 4) {
                    ForEach(filtered) { item in
                        bookmarkRow(item, pm: pm)
                    }
                }
                .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.bookmarks)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.bookmarks.isEmpty)
    }

    private var starredTab: some View {
        let pm = profileManager
        let starred = pm.filteredBookmarks(query: uiState.bookmarkFilterQuery, starredOnly: true)
        let activeURL = browserController.omniboxText
        let canStarCurrent = activeURL.hasPrefix("http://") || activeURL.hasPrefix("https://")

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeader("Starred Websites (\(pm.starredWebsites.count))")
                Spacer()
                if canStarCurrent {
                    let isCurrentlyStarred = pm.isStarred(activeURL)
                    pillButton(isCurrentlyStarred ? "Unstar This Page" : "+ Star This Page") {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            _ = pm.toggleStar(urlString: activeURL, title: browserController.tabManager.activeTab?.title)
                        }
                    }
                }
            }

            if starred.isEmpty {
                Text("No starred websites for \(pm.profile.displayName) yet. Click the star icon inside the address bar to pin favorites here.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 4) {
                    ForEach(starred) { item in
                        bookmarkRow(item, pm: pm)
                    }
                }
                .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.starredWebsites)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.85), value: pm.starredWebsites.isEmpty)
    }

    private func bookmarkRow(_ item: BookmarkEntry, pm: LunarProfileManager) -> some View {
        HStack(spacing: 8) {
            ChromeIconButton(
                systemName: item.isStarred ? "star.fill" : "star",
                isActive: item.isStarred,
                helpText: item.isStarred ? "Unstar" : "Star Website"
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    pm.toggleStar(id: item.id)
                }
            }
            Button {
                _ = browserController.openNewTab(urlString: item.urlString, isDisposable: false)
                uiState.showSettings = false
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .medium))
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
            ChromeIconButton(systemName: "trash", helpText: "Delete bookmark") {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                    pm.removeBookmark(id: item.id)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
    }

    private func createProfileFromDraft() {
        let name = uiState.newProfileNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
            let created = profileManager.createProfile(displayName: name)
            uiState.profileNameDraft = created.displayName
            uiState.profileEmailDraft = created.email
            uiState.newProfileNameDraft = ""
            uiState.showNewProfileField = false
        }
    }

    private var extensionsTab: some View {
        let em = extensionsManager
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeader("Lunar Extensions")
                Spacer()
                pillButton("Add Extension…") {
                    em.promptAddExtension()
                }
            }

            if em.extensions.isEmpty {
                Text("No WebExtensions loaded yet. Add an unpacked Safari / Chrome WebExtension folder containing manifest.json to run it natively via WebKit.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.50))
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 8) {
                    ForEach(em.extensions) { ext in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Toggle("", isOn: Binding(
                                    get: { ext.isEnabled },
                                    set: { em.setEnabled($0, for: ext.id) }
                                ))
                                .labelsHidden()
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ext.version.isEmpty ? ext.name : "\(ext.name) \(ext.version)")
                                        .font(.system(size: 12.5, weight: .medium))
                                    Text(ext.path)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.primary.opacity(0.42))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                ChromeIconButton(systemName: "trash", helpText: "Remove extension") {
                                    em.removeExtension(id: ext.id)
                                }
                            }
                            if let err = ext.lastError, !err.isEmpty {
                                Text(err)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.primary.opacity(0.65))
                            }
                        }
                    }
                }
            }

            if !em.statusMessage.isEmpty {
                Text(em.statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.55))
            }

            HStack {
                sectionHeader("Safari Extensions on This Mac")
                Spacer()
                pillButton("Scan Mac") {
                    em.scanInstalledSafariExtensions()
                }
            }
            .padding(.top, 4)

            Text("macOS prevents third-party apps from loading another app's sandboxed .appex directly. Open the host app below, or add an unpacked WebExtension above.")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.primary.opacity(0.45))

            if !em.installedSafariExtensions.isEmpty {
                VStack(spacing: 6) {
                    ForEach(em.installedSafariExtensions) { ext in
                        HStack(spacing: 8) {
                            Image(systemName: "puzzlepiece.extension")
                                .font(.system(size: 12, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(0.65))
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(ext.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                Text(ext.hostAppName)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                            pillButton("Open") {
                                em.openHostApp(ext)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if em.installedSafariExtensions.isEmpty {
                em.scanInstalledSafariExtensions()
            }
        }
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Search Engine") {
                Picker("", selection: Binding(
                    get: { browserController.settings.searchEngine },
                    set: {
                        var updated = browserController.settings
                        updated.setSearchEngine($0)
                        browserController.settings = updated
                    }
                )) {
                    ForEach(SearchEngine.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            Toggle("Prefetching", isOn: $browserController.settings.prefetchEnabled)
                .font(.system(size: 12.5))
            Toggle("Low-bandwidth mode", isOn: $browserController.settings.lowBandwidthMode)
                .font(.system(size: 12.5))
            HStack(spacing: 8) {
                pillButton("Set as Default Browser") {
                    let appURL = Bundle.main.bundleURL
                    NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "https") { _ in }
                    NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http") { _ in }
                }
                pillButton("Run Onboarding Again") {
                    uiState.showSettings = false
                    uiState.onboardingState.step = 0
                    uiState.showOnboarding = true
                }
            }
            .padding(.top, 4)
        }
    }

    private var privacyTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Privacy Shield")
            Toggle("Strip tracking parameters (utm_*, fbclid, gclid)", isOn: $browserController.settings.stripTrackingParameters)
                .font(.system(size: 12.5))

            settingsRow("Content Blocker") {
                Text(browserController.contentBlocker.isRuleListLoaded
                     ? (browserController.contentBlocker.didLoadFromCache ? "Cached" : "Active")
                     : "Loading")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.60))
            }

            HStack(spacing: 8) {
                pillButton("Clear Cookies") {
                    browserController.clearCookiesOnly {
                        uiState.privacyStatusMessage = "Cookies cleared for current workspace."
                    }
                }
                pillButton("Clear All Site Data") {
                    browserController.clearCookiesAndSiteData {
                        uiState.privacyStatusMessage = "All site data cleared."
                    }
                }
                pillButton("New Stealth Tab") {
                    _ = browserController.openNewTab(isDisposable: true)
                    uiState.stealthPhrase = browserController.randomStealthPhrase()
                    uiState.showSettings = false
                }
            }

            if !uiState.privacyStatusMessage.isEmpty {
                Text(uiState.privacyStatusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.55))
            }

            sectionHeader("Optional Integrations")
            integrationRow(status: OptionalIntegrations.uBlockOriginLiteStatus())
            integrationRow(status: OptionalIntegrations.protonVPNStatus())
            integrationRow(status: OptionalIntegrations.bitwardenStatus())
        }
    }

    private var modesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Operating Mode") {
                Picker("", selection: Binding(
                    get: { browserController.settings.operatingMode },
                    set: { browserController.applyOperatingMode($0) }
                )) {
                    ForEach(OperatingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }

            HStack {
                Text("\(browserController.residentWebViewCount) resident · \(browserController.tabManager.hibernatedCount) hibernated")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.55))
                Spacer()
                pillButton("Hibernate Inactive") {
                    let count = browserController.optimizeMemoryNow()
                    uiState.lastMemoryMessage = count > 0 ? "Hibernated \(count) tab(s)" : "Already optimal"
                }
            }

            Toggle("Focus Mode (hide chrome)", isOn: $uiState.isFocusMode)
                .font(.system(size: 12.5))

            pillButton("Open Performance Center") {
                uiState.showSettings = false
                uiState.showPerformanceCenter = true
            }
        }
    }

    private var mediaTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("MetalFX spatial upscaling", isOn: $browserController.settings.isMetalFXEnabled)
                .font(.system(size: 12.5))
            settingsRow("Scaling") {
                Picker("", selection: $browserController.settings.scalingMode) {
                    ForEach(ScalingMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            settingsRow("Sharpening") {
                Picker("", selection: Binding(
                    get: { browserController.settings.sharpeningMode },
                    set: { mode in
                        browserController.settings.sharpeningMode = mode
                        browserController.settings.casIntensity = mode.defaultCASIntensity
                    }
                )) {
                    ForEach(SharpeningMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
            settingsRow("Ultrawide") {
                Picker("", selection: $browserController.settings.ultrawideMode) {
                    ForEach(UltrawideMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 170)
            }
        }
    }

    private var actionsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(browserController.quickActionsStore.actions) { item in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { item.isEnabled },
                        set: { browserController.quickActionsStore.setEnabled($0, for: item.id) }
                    ))
                    .labelsHidden()
                    Image(systemName: item.iconName)
                        .font(.system(size: 12, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.primary.opacity(0.65))
                        .frame(width: 18)
                    Text(item.title)
                        .font(.system(size: 12.5))
                    Spacer()
                    Text(item.shortcut)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.45))
                }
            }
            pillButton("Reset Shortcuts to Defaults") {
                browserController.quickActionsStore.resetToDefaults()
            }
            .padding(.top, 4)
        }
    }

    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsRow("Appearance") {
                Picker("", selection: Binding(
                    get: { browserController.settings.appearanceMode },
                    set: { browserController.setAppearanceMode($0) }
                )) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }
            settingsRow("Tab Layout") {
                Picker("", selection: Binding(
                    get: { browserController.settings.tabLayout },
                    set: { mode in
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                            var updated = browserController.settings
                            updated.tabLayout = mode
                            browserController.settings = updated
                            if mode == .vertical {
                                uiState.showSidebar = true
                            }
                        }
                    }
                )) {
                    ForEach(TabLayoutMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)
            }
            Text("Uses native macOS appearance with Liquid Glass.")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.48))
        }
    }

    private func integrationRow(status: OptionalIntegrationStatus) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(status.name)
                    .font(.system(size: 12.5, weight: .medium))
                if status.isInstalled {
                    Text("Installed")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.50))
                }
                Spacer()
                pillButton(status.isInstalled ? "Open" : status.downloadLabel) {
                    OptionalIntegrations.openOrDownload(status)
                }
            }
            Text(status.limitationNote)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.primary.opacity(0.45))
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(Color.primary.opacity(0.45))
    }

    private func settingsRow<Control: View>(_ label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.90))
            Spacer()
            control()
        }
    }

    private func pillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.primary.opacity(0.90))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(0.10)))
    }
}
