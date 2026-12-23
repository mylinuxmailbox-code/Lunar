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

/// Zero-overhead local `NSEvent` key monitor that fires user-defined `⌥⌘ + Key` website shortcuts.
public struct WebsiteShortcutKeyMonitorView: NSViewRepresentable {
    let onTrigger: (String) -> Bool

    public init(onTrigger: @escaping (String) -> Bool) {
        self.onTrigger = onTrigger
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onTrigger: onTrigger)
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.install()
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onTrigger = onTrigger
    }

    public static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    @MainActor
    public final class Coordinator {
        var onTrigger: (String) -> Bool
        private var monitor: Any?

        init(onTrigger: @escaping (String) -> Bool) {
            self.onTrigger = onTrigger
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                // Fire strictly for Option + Command + single letter/number (no Shift/Control conflicts).
                guard flags == [.option, .command],
                      let chars = event.charactersIgnoringModifiers?.lowercased(),
                      chars.count == 1,
                      let ch = chars.first,
                      ch.isLetter || ch.isNumber else {
                    return event
                }
                return self.onTrigger(String(ch)) ? nil : event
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
