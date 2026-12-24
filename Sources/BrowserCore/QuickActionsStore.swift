import Foundation

public struct QuickActionItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var iconName: String
    public var shortcut: String
    public var isEnabled: Bool

    public init(id: String, title: String, iconName: String, shortcut: String, isEnabled: Bool = true) {
        self.id = id
        self.title = title
        self.iconName = iconName
        self.shortcut = shortcut
        self.isEnabled = isEnabled
    }
}

/// Customizable, non-AI keyboard-driven Quick Actions registry with conflict detection & persistence.
@MainActor
public final class QuickActionsStore: ObservableObject {
    @Published public private(set) var actions: [QuickActionItem]

    private let defaults: UserDefaults
    private static let storageKey = "com.lunar.quick-actions.v1"

    public static let defaultActions: [QuickActionItem] = [
        QuickActionItem(id: "new-tab", title: "New Tab", iconName: "plus", shortcut: "⌘T"),
        QuickActionItem(id: "new-stealth-tab", title: "New Stealth Tab", iconName: "eye.slash", shortcut: "Cmd+Shift+N"),
        QuickActionItem(id: "close-tab", title: "Close Tab", iconName: "xmark", shortcut: "⌘W"),
        QuickActionItem(id: "toggle-sidebar", title: "Toggle Sidebar", iconName: "sidebar.left", shortcut: "⌘S"),
        QuickActionItem(id: "toggle-focus", title: "Toggle Focus Mode", iconName: "viewfinder", shortcut: "Cmd+Shift+F"),
        QuickActionItem(id: "open-downloads", title: "Downloads", iconName: "arrow.down.circle", shortcut: "⌘J"),
        QuickActionItem(id: "open-privacy", title: "Privacy Shield", iconName: "lock.shield", shortcut: "Cmd+Shift+P"),
        QuickActionItem(id: "open-performance", title: "Performance Center", iconName: "speedometer", shortcut: "Option+Cmd+P"),
        QuickActionItem(id: "hibernate-tabs", title: "Hibernate Inactive Tabs", iconName: "moon.zzz", shortcut: ""),
        QuickActionItem(id: "open-settings", title: "Settings", iconName: "gearshape", shortcut: "⌘,")
    ]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([QuickActionItem].self, from: data),
           !decoded.isEmpty {
            self.actions = decoded
        } else {
            self.actions = Self.defaultActions
        }
    }

    public var enabledActions: [QuickActionItem] {
        actions.filter(\.isEnabled)
    }

    public func setEnabled(_ enabled: Bool, for id: String) {
        guard let idx = actions.firstIndex(where: { $0.id == id }) else { return }
        actions[idx].isEnabled = enabled
        persist()
    }

    /// Assigns a shortcut; returns conflicting action ID if another enabled action already uses it.
    @discardableResult
    public func updateShortcut(_ shortcut: String, for id: String) -> String? {
        let normalized = shortcut.trimmingCharacters(in: .whitespaces)
        if !normalized.isEmpty,
           let conflict = actions.first(where: { $0.id != id && $0.isEnabled && $0.shortcut == normalized }) {
            return conflict.id
        }
        guard let idx = actions.firstIndex(where: { $0.id == id }) else { return nil }
        actions[idx].shortcut = normalized
        persist()
        return nil
    }

    public func resetToDefaults() {
        actions = Self.defaultActions
        persist()
    }

    public func filtered(query: String) -> [QuickActionItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let active = enabledActions
        guard !q.isEmpty else { return active }
        return active.filter { $0.title.lowercased().contains(q) }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(actions) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
