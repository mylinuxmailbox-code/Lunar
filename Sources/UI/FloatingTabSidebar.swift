import BrowserCore
import SwiftUI

/// Single 230pt-wide floating Liquid Glass sidebar panel.
/// Zero nested `.glassEffect()`, zero glowing outlines, zero decorative dividers.
public struct FloatingTabSidebar: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var tabManager: TabManager
    let namespace: Namespace.ID

    public init(
        browserController: BrowserController,
        tabManager: TabManager,
        namespace: Namespace.ID
    ) {
        self.browserController = browserController
        self.tabManager = tabManager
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
                            Image(systemName: tab.isSuspended ? "moon.zzz" : (tab.isPinned ? "pin.fill" : "globe"))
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

            HStack(spacing: 4) {
                ForEach(BrowserProfileKind.allCases, id: \.self) { kind in
                    let selected = browserController.workspaceManager.activeKind == kind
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
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .frame(width: 230)
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .glassEffectID("lunar-floating-sidebar", in: namespace)
    }

    private func label(for kind: BrowserProfileKind) -> String {
        switch kind {
        case .default: return "Main"
        case .work: return "Work"
        case .development: return "Dev"
        }
    }
}
