import BrowserCore
import Shared
import SwiftUI
import ThemeEngine

@MainActor
public final class NewTabPageViewModel: ObservableObject {
    @Published public var query: String = ""
    public init() {}
}

public struct NewTabPageView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var viewModel: NewTabPageViewModel
    let tokens: LunarThemeTokens

    private let quickLinks: [(title: String, url: String, icon: String)] = [
        ("Apple", "https://www.apple.com", "apple.logo"),
        ("GitHub", "https://github.com", "chevron.left.forwardslash.chevron.right"),
        ("Wikipedia", "https://www.wikipedia.org", "book.closed"),
        ("Hacker News", "https://news.ycombinator.com", "newspaper")
    ]

    public init(browserController: BrowserController, viewModel: NewTabPageViewModel, tokens: LunarThemeTokens) {
        self.browserController = browserController
        self.viewModel = viewModel
        self.tokens = tokens
    }

    public var body: some View {
        ZStack {
            tokens.contentViewportBackground.swiftUIColor
            RadialGradient(
                colors: [
                    tokens.accentPrimary.swiftUIColor.opacity(tokens.isDark ? 0.14 : 0.07),
                    Color.clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: 420
            )

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [tokens.accentSecondary.swiftUIColor, tokens.accentPrimary.swiftUIColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text("Lunar")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                    Text("Browse Beyond · \(browserController.workspaceManager.activeKind.rawValue)")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                }

                // Centered search bar
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13))
                        .foregroundStyle(tokens.mutedText.swiftUIColor)
                    TextField("Search with \(browserController.settings.searchEngine.rawValue) or enter URL", text: $viewModel.query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                        .onSubmit { submit() }
                    if !viewModel.query.isEmpty {
                        Button(action: submit) {
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(tokens.accentPrimary.swiftUIColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 520, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                        .fill(tokens.elevatedSurface.swiftUIColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.lg, style: .continuous)
                        .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 1)
                )

                // Quick links row
                HStack(spacing: 12) {
                    ForEach(quickLinks, id: \.url) { item in
                        Button {
                            browserController.navigate(to: item.url)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(tokens.accentSecondary.swiftUIColor)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                            .fill(tokens.elevatedSurface.swiftUIColor)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                            .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8)
                                    )
                                Text(item.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(tokens.secondaryText.swiftUIColor)
                            }
                            .frame(width: 78)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(32)
        }
    }

    private func submit() {
        let q = viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        viewModel.query = ""
        browserController.navigate(to: q)
    }
}
