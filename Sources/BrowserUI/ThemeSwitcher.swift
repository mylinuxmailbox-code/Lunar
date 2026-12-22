import BrowserCore
import Shared
import SwiftUI
import ThemeEngine
import UniformTypeIdentifiers

@MainActor
public final class ThemeSwitcherViewModel: ObservableObject {
    @Published public var statusMessage: String = ""
    public init() {}
}

public struct ThemeSwitcherView: View {
    @ObservedObject var browserController: BrowserController
    @ObservedObject var themeManager: ThemeManager
    @ObservedObject var viewModel: ThemeSwitcherViewModel
    let tokens: LunarThemeTokens
    let onThemeApplied: () -> Void

    public init(
        browserController: BrowserController,
        themeManager: ThemeManager,
        viewModel: ThemeSwitcherViewModel,
        tokens: LunarThemeTokens,
        onThemeApplied: @escaping () -> Void
    ) {
        self.browserController = browserController
        self.themeManager = themeManager
        self.viewModel = viewModel
        self.tokens = tokens
        self.onThemeApplied = onThemeApplied
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LunarDesign.Spacing.md) {
            HStack {
                Text("Themes & Appearance")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                Spacer()
            }

            Picker("", selection: Binding(
                get: { browserController.settings.appearanceMode },
                set: {
                    browserController.setAppearanceMode($0)
                    onThemeApplied()
                }
            )) {
                ForEach(AppearanceMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            ScrollView {
                VStack(spacing: LunarDesign.Spacing.sm) {
                    ForEach(themeManager.themes) { theme in
                        LunarThemePreviewCard(
                            theme: theme,
                            isSelected: theme.manifest.id == themeManager.activeThemeID
                        ) {
                            browserController.selectTheme(id: theme.manifest.id)
                            onThemeApplied()
                        }
                    }
                }
            }
            .frame(maxHeight: 340)

            Rectangle()
                .fill(tokens.separator.swiftUIColor)
                .frame(height: 0.8)

            Button {
                let panel = NSOpenPanel()
                let lunar = UTType(filenameExtension: "lunartheme") ?? .data
                let legacy = UTType(filenameExtension: "profaritheme") ?? .data
                panel.allowedContentTypes = [lunar, legacy]
                panel.allowsMultipleSelection = false
                if panel.runModal() == .OK, let url = panel.url {
                    do {
                        let installed = try themeManager.installArchive(at: url)
                        browserController.selectTheme(id: installed.id)
                        viewModel.statusMessage = "Installed \(installed.manifest.name)"
                        onThemeApplied()
                    } catch {
                        viewModel.statusMessage = error.localizedDescription
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.square")
                        .font(.system(size: 12))
                    Text("Import .lunartheme Archive…")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(tokens.primaryText.swiftUIColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: LunarDesign.Radius.sm, style: .continuous)
                        .fill(tokens.hoverFill.swiftUIColor)
                )
            }
            .buttonStyle(.plain)

            if !viewModel.statusMessage.isEmpty {
                Text(viewModel.statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(tokens.secondaryText.swiftUIColor)
            }
        }
        .padding(LunarDesign.Spacing.lg)
        .frame(width: 296)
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
