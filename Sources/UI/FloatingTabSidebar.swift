import BrowserCore
import SwiftUI

@MainActor
public final class SidebarWorkspaceUIState: ObservableObject {
    @Published public var showAddWorkspacePopover: Bool = false
    @Published public var newWorkspaceName: String = ""
    public init() {}
}

/// Single 230pt-wide floating Liquid Glass sidebar panel.
/// Zero nested `.glassEffect()`, zero glowing outlines, zero decorative dividers.
public struct FloatingTabSidebar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    @ObservedObject var workspaceManager: WorkspaceManager
    @ObservedObject var uiState: SidebarWorkspaceUIState
    let namespace: Namespace.ID

    public init(
        browserController: BrowserController,
        tabManager: TabManager,
        uiState: SidebarWorkspaceUIState,
        namespace: Namespace.ID
    ) {
        self.browserController = browserController
        self.tabManager = tabManager
        self.workspaceManager = browserController.workspaceManager
        self.uiState = uiState
        self.namespace = namespace
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tabs")
                .font(.system(size: 11, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(Color.primary.opacity(0.50))
                .padding(.horizontal, 12)
                .padding(.top, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(tabManager.tabs) { tab in
                        let isActive = tab.id == tabManager.activeTabID
                        HStack(spacing: 8) {
                            Image(systemName: tab.isSuspended ? "moon.zzz" : (tab.isPinned ? "pin.fill" : (tab.isDisposable ? "eye.slash" : "globe")))
                                .font(.system(size: 12.5, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(Color.primary.opacity(isActive ? 0.90 : 0.55))

                            Text(tab.title.isEmpty ? "New Tab" : tab.title)
                                .font(.system(size: 12.5, weight: isActive ? .medium : .regular))
                                .foregroundStyle(Color.primary.opacity(isActive ? 0.95 : 0.72))
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Button {
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                    browserController.closeTab(id: tab.id)
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                                    .frame(width: 18, height: 18)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .opacity(isActive ? 0.9 : 0.4)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(
                            Group {
                                if isActive {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.primary.opacity(0.10))
                                }
                            }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                browserController.selectTab(id: tab.id)
                            }
                        }
                        .contextMenu {
                            Button("Duplicate Tab") {
                                _ = browserController.duplicateTab(id: tab.id)
                            }
                            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") {
                                tabManager.setSafeguard(id: tab.id, isPinned: !tab.isPinned)
                            }
                            Divider()
                            Button("Close Tab") {
                                browserController.closeTab(id: tab.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 0)

            // Scrollable workspace pills + Switcher Menu + Add Workspace (+) button
            HStack(spacing: 4) {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 4) {
                        ForEach(BrowserProfileKind.allCases, id: \.self) { kind in
                            let selected = workspaceManager.activeCustomWorkspaceID == nil && workspaceManager.activeKind == kind
                            Button {
                                browserController.switchWorkspace(kind)
                            } label: {
                                Text(label(for: kind))
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(Color.primary.opacity(selected ? 0.92 : 0.55))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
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

                        ForEach(workspaceManager.customWorkspaces) { ws in
                            let selected = workspaceManager.activeCustomWorkspaceID == ws.id
                            Button {
                                workspaceManager.selectCustomWorkspace(id: ws.id)
                            } label: {
                                Text(ws.name)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(Color.primary.opacity(selected ? 0.92 : 0.55))
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Group {
                                            if selected {
                                                Capsule().fill(Color.primary.opacity(0.10))
                                            }
                                        }
                                    )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete Workspace") {
                                    workspaceManager.removeCustomWorkspace(id: ws.id)
                                }
                            }
                        }
                    }
                }

                if !workspaceManager.customWorkspaces.isEmpty {
                    Menu {
                        Section("Built-in") {
                            ForEach(BrowserProfileKind.allCases, id: \.self) { kind in
                                let selected = workspaceManager.activeCustomWorkspaceID == nil && workspaceManager.activeKind == kind
                                Button {
                                    browserController.switchWorkspace(kind)
                                } label: {
                                    if selected {
                                        Label(label(for: kind), systemImage: "checkmark")
                                    } else {
                                        Text(label(for: kind))
                                    }
                                }
                            }
                        }
                        Section("Custom Workspaces") {
                            ForEach(workspaceManager.customWorkspaces) { ws in
                                let selected = workspaceManager.activeCustomWorkspaceID == ws.id
                                Button {
                                    workspaceManager.selectCustomWorkspace(id: ws.id)
                                } label: {
                                    if selected {
                                        Label(ws.name, systemImage: "checkmark")
                                    } else {
                                        Text(ws.name)
                                    }
                                }
                            }
                        }
                        if let activeID = workspaceManager.activeCustomWorkspaceID {
                            Divider()
                            Button("Delete Active Workspace", role: .destructive) {
                                workspaceManager.removeCustomWorkspace(id: activeID)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 11, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Switch Workspace")
                }

                ChromeIconButton(
                    systemName: "plus",
                    helpText: "Add Workspace"
                ) {
                    uiState.showAddWorkspacePopover.toggle()
                }
                .popover(isPresented: $uiState.showAddWorkspacePopover, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("New Workspace")
                            .font(.system(size: 12.5, weight: .semibold))
                        TextField("Workspace name", text: $uiState.newWorkspaceName)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5))
                            .frame(width: 190)
                            .onSubmit { createWorkspace() }
                        HStack {
                            Button("Cancel") {
                                uiState.newWorkspaceName = ""
                                uiState.showAddWorkspacePopover = false
                            }
                            .controlSize(.small)
                            Spacer()
                            Button("Add") { createWorkspace() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(uiState.newWorkspaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(12)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)
        }
        .frame(width: 230)
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .glassEffectID("lunar-floating-sidebar", in: namespace)
    }

    private func createWorkspace() {
        let name = uiState.newWorkspaceName
        guard workspaceManager.addCustomWorkspace(name: name) != nil else { return }
        uiState.newWorkspaceName = ""
        uiState.showAddWorkspacePopover = false
    }

    private func label(for kind: BrowserProfileKind) -> String {
        switch kind {
        case .default: return "Main"
        case .work: return "Work"
        case .development: return "Dev"
        }
    }
}
