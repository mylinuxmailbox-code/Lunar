import SwiftUI
import ThemeEngine

public struct OmniboxView: View {
    @Binding var text: String
    let tokens: LunarThemeTokens
    let onSubmit: (String) -> Void

    public init(text: Binding<String>, tokens: LunarThemeTokens, onSubmit: @escaping (String) -> Void) {
        self._text = text
        self.tokens = tokens
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: LunarDesign.Spacing.xs) {
            Image(systemName: text.lowercased().hasPrefix("https://") ? "lock.fill" : "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(text.lowercased().hasPrefix("https://") ? tokens.success.swiftUIColor : tokens.mutedText.swiftUIColor)

            TextField("Search or enter website", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(tokens.primaryText.swiftUIColor)
                .onSubmit {
                    onSubmit(text)
                }

            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                }
                .buttonStyle(.plain)
                .help("Clear address bar")
            }
        }
        .padding(.horizontal, LunarDesign.Spacing.md)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                .fill(tokens.urlBarBackground.swiftUIColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.9)
        )
    }
}
