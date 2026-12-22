import AIEngine
import Shared
import SwiftUI
import ThemeEngine

public struct AgentSidebarView: View {
    @ObservedObject var agent: BrowserAgent
    let tokens: LunarThemeTokens

    public init(agent: BrowserAgent, tokens: LunarThemeTokens) {
        self.agent = agent
        self.tokens = tokens
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: LunarDesign.Spacing.md) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(tokens.accentPrimary.swiftUIColor)
                    Text("Lunar AI")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(tokens.primaryText.swiftUIColor)
                }
                Spacer()
                Text(agent.provider.isAvailable ? "On-Device" : "Fallback")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(agent.provider.isAvailable ? tokens.success.swiftUIColor : tokens.warning.swiftUIColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill((agent.provider.isAvailable ? tokens.success.swiftUIColor : tokens.warning.swiftUIColor).opacity(0.16))
                    )
            }

            HStack {
                Text(agent.statusText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(tokens.secondaryText.swiftUIColor)
                Spacer()
                Text(agent.personality.rawValue)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(tokens.mutedText.swiftUIColor)
            }

            Rectangle()
                .fill(tokens.separator.swiftUIColor)
                .frame(height: 0.8)

            ScrollView {
                VStack(alignment: .leading, spacing: LunarDesign.Spacing.sm) {
                    if agent.messages.isEmpty {
                        Text("Ask Lunar to summarize the current page or run safe commands like \"open apple.com\".")
                            .font(.system(size: 12))
                            .foregroundStyle(tokens.mutedText.swiftUIColor)
                            .padding(.top, 8)
                    }
                    ForEach(agent.messages) { msg in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(msg.role == "user" ? "You" : "Lunar AI")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(tokens.mutedText.swiftUIColor)
                            Text(msg.text)
                                .font(.system(size: 12.5))
                                .foregroundStyle(tokens.primaryText.swiftUIColor)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                                .fill(msg.role == "user" ? tokens.accentSoftFill.swiftUIColor : tokens.urlBarBackground.swiftUIColor)
                        )
                    }
                }
            }

            HStack(spacing: 6) {
                TextField("Ask or run command…", text: $agent.promptDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(tokens.primaryText.swiftUIColor)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                            .fill(tokens.urlBarBackground.swiftUIColor)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LunarDesign.Radius.md, style: .continuous)
                            .strokeBorder(tokens.borderSubtle.swiftUIColor, lineWidth: 0.8)
                    )
                    .onSubmit(send)

                Button(action: agent.isRunning ? { agent.cancelCurrentTask() } : send) {
                    Image(systemName: agent.isRunning ? "stop.fill" : "arrow.up")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: LunarDesign.Radius.sm + 1, style: .continuous)
                                .fill(agent.isRunning ? tokens.destructive.swiftUIColor : tokens.accentPrimary.swiftUIColor)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(LunarDesign.Spacing.md)
        .frame(width: 292)
        .background(tokens.sidebarBackground.swiftUIColor)
    }

    private func send() {
        let text = agent.promptDraft
        agent.promptDraft = ""
        agent.sendUserPrompt(text)
    }
}
