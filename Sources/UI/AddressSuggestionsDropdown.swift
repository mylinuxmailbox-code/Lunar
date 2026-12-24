import AppKit
import BrowserCore
import SwiftUI

/// Lightweight Liquid Glass dropdown beneath the address bar showing indexed history,
/// starred websites, and named bookmark list entries for instant Enter/click navigation.
public struct AddressSuggestionsDropdown: View {
    let suggestions: [LunarProfileManager.AddressSuggestion]
    let selectedIndex: Int
    let onSelect: (LunarProfileManager.AddressSuggestion) -> Void

    public init(
        suggestions: [LunarProfileManager.AddressSuggestion],
        selectedIndex: Int,
        onSelect: @escaping (LunarProfileManager.AddressSuggestion) -> Void
    ) {
        self.suggestions = suggestions
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, item in
                let isSelected = index == selectedIndex
                Button {
                    onSelect(item)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.iconName)
                            .font(.system(size: 11.5, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.primary.opacity(isSelected ? 0.92 : 0.58))
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.92))
                                .lineLimit(1)
                            Text(item.subtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color.primary.opacity(0.45))
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "return")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(isSelected ? 0.55 : 0.22))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(isSelected ? 0.10 : 0.0))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(width: 460)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Zero-overhead local `NSEvent` key monitor that fires:
/// - User-defined `⌥⌘ + Key` website shortcuts (immune to Caps Lock / Fn / Option dead-keys)
/// - `⌘⇧F` to toggle Focus Mode even when `WKWebView` owns keyboard focus
/// - `Esc` to exit Focus Mode safely when requested by `onEscape`
public struct WebsiteShortcutKeyMonitorView: NSViewRepresentable {
    let onTrigger: (String) -> Bool
    var onToggleFocusMode: (() -> Void)? = nil
    var onEscape: (() -> Bool)? = nil

    public init(
        onTrigger: @escaping (String) -> Bool,
        onToggleFocusMode: (() -> Void)? = nil,
        onEscape: (() -> Bool)? = nil
    ) {
        self.onTrigger = onTrigger
        self.onToggleFocusMode = onToggleFocusMode
        self.onEscape = onEscape
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onTrigger: onTrigger, onToggleFocusMode: onToggleFocusMode, onEscape: onEscape)
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.install()
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onTrigger = onTrigger
        context.coordinator.onToggleFocusMode = onToggleFocusMode
        context.coordinator.onEscape = onEscape
    }

    public static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    @MainActor
    public final class Coordinator {
        var onTrigger: (String) -> Bool
        var onToggleFocusMode: (() -> Void)?
        var onEscape: (() -> Bool)?
        private var monitor: Any?

        // Reliable ANSI keyCode -> ASCII fallback so Option dead-keys never swallow shortcuts.
        private static let keyCodeMap: [UInt16: String] = [
            0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h", 34: "i",
            38: "j", 40: "k", 37: "l", 46: "m", 45: "n", 31: "o", 35: "p", 12: "q",
            15: "r", 1: "s", 17: "t", 32: "u", 9: "v", 13: "w", 7: "x", 16: "y", 6: "z",
            29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9"
        ]

        init(
            onTrigger: @escaping (String) -> Bool,
            onToggleFocusMode: (() -> Void)?,
            onEscape: (() -> Bool)?
        ) {
            self.onTrigger = onTrigger
            self.onToggleFocusMode = onToggleFocusMode
            self.onEscape = onEscape
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

                // Escape key (keyCode 53) exits Focus Mode safely if no overlay is open.
                if event.keyCode == 53 && flags.isEmpty {
                    if let onEscape = self.onEscape, onEscape() {
                        return nil
                    }
                    return event
                }

                // Cmd + Shift + F toggles Focus Mode even when WKWebView has focus.
                if flags == [.command, .shift],
                   (event.charactersIgnoringModifiers?.lowercased() == "f" || event.keyCode == 3) {
                    if let onToggleFocusMode = self.onToggleFocusMode {
                        onToggleFocusMode()
                        return nil
                    }
                }

                // Option + Command + single letter/number fires saved website shortcut.
                if flags == [.option, .command] {
                    let key: String?
                    if let chars = event.charactersIgnoringModifiers?.lowercased(),
                       chars.count == 1,
                       let ch = chars.first,
                       ch.isASCII && (ch.isLetter || ch.isNumber) {
                        key = String(ch)
                    } else {
                        key = Self.keyCodeMap[event.keyCode]
                    }
                    if let key, self.onTrigger(key) {
                        return nil
                    }
                }
                return event
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        isolated deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }
}
