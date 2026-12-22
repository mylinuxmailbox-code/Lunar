import BrowserCore
import Foundation
import Shared

public struct AgentMessage: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let role: String
    public let text: String

    public init(id: UUID = UUID(), role: String, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

/// Privacy-first local AI browser agent backed by Apple's `FoundationModels` framework.
@MainActor
public final class BrowserAgent: ObservableObject {
    @Published public var messages: [AgentMessage] = []
    @Published public var promptDraft: String = ""
    @Published public var isRunning: Bool = false
    @Published public var statusText: String = "Ready"
    @Published public var history: [AgentActionRecord] = []
    @Published public var personality: AIPersonality

    public let provider = FoundationModelProvider()
    public let toolRegistry = AgentToolRegistry()
    public let memory = AgentMemory()
    private let executor: BrowserActionExecutor
    private var currentTask: Task<Void, Never>?

    public var systemInstructions: String {
        switch personality {
        case .minimal:
            return """
            You are Lunar's minimal on-device macOS browser assistant.
            Answer concisely only when explicitly asked. Never invent facts or use cloud APIs.
            """
        case .balanced:
            return """
            You are Lunar's private, on-device macOS browser assistant.
            Base all page summaries strictly on provided content. Never invent facts.
            Suggest safe next steps while asking before sensitive actions. Never transmit user data to cloud services.
            """
        case .proactive:
            return """
            You are Lunar's proactive on-device macOS browser assistant.
            Summarize clearly, highlight actionable insights, and propose helpful follow-ups.
            Always respect tool permission confirmations and never fabricate page facts.
            """
        case .autonomous:
            return """
            You are Lunar's autonomous on-device macOS browser assistant.
            Break down tasks into safe, permitted browser steps while strictly honoring permission gates.
            Never bypass user confirmation for sensitive actions and never invent facts.
            """
        }
    }

    public init(browserController: BrowserController) {
        self.executor = BrowserActionExecutor(browserController: browserController)
        self.personality = browserController.settings.aiPersonality
    }

    public func setPersonality(_ mode: AIPersonality) {
        personality = mode
    }

    public func cancelCurrentTask() {
        currentTask?.cancel()
        currentTask = nil
        isRunning = false
        statusText = "Cancelled"
    }

    public func sendUserPrompt(_ prompt: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        messages.append(AgentMessage(role: "user", text: trimmed))
        isRunning = true
        statusText = "Thinking locally..."

        currentTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isRunning = false
                self.currentTask = nil
            }

            // Simple deterministic tool routing for common safe commands.
            if trimmed.lowercased().hasPrefix("go to ") || trimmed.lowercased().hasPrefix("open ") {
                let target = trimmed.split(separator: " ", maxSplits: 2).last.map(String.init) ?? ""
                do {
                    let result = try await self.executor.execute(tool: "NavigateToURL", argument: target, approvedByUser: false)
                    self.recordAction(tool: "NavigateToURL", summary: result, status: "ok")
                    self.messages.append(AgentMessage(role: "assistant", text: result))
                    self.statusText = "Done"
                } catch {
                    self.messages.append(AgentMessage(role: "assistant", text: error.localizedDescription))
                    self.statusText = "Error"
                }
                return
            }

            if trimmed.lowercased().contains("summarize") {
                do {
                    let pageText = try await self.executor.execute(tool: "ExtractPageContent", argument: "", approvedByUser: false)
                    self.recordAction(tool: "ExtractPageContent", summary: "Extracted \(pageText.count) chars", status: "ok")
                    if self.provider.isAvailable {
                        let summary = try await self.provider.respond(
                            instructions: self.systemInstructions,
                            prompt: "Summarize this webpage concisely in 3 bullet points:\n\n\(pageText.prefix(4000))"
                        )
                        self.messages.append(AgentMessage(role: "assistant", text: summary))
                    } else {
                        let excerpt = pageText.prefix(280)
                        self.messages.append(AgentMessage(role: "assistant", text: "FoundationModels unavailable on this Mac. Page excerpt:\n\(excerpt)..."))
                    }
                    self.statusText = "Done"
                } catch {
                    self.messages.append(AgentMessage(role: "assistant", text: error.localizedDescription))
                    self.statusText = "Error"
                }
                return
            }

            if self.provider.isAvailable {
                do {
                    let reply = try await self.provider.respond(instructions: self.systemInstructions, prompt: trimmed)
                    self.messages.append(AgentMessage(role: "assistant", text: reply))
                    self.statusText = "Done"
                } catch {
                    self.messages.append(AgentMessage(role: "assistant", text: error.localizedDescription))
                    self.statusText = "Error"
                }
            } else {
                self.messages.append(AgentMessage(role: "assistant", text: "On-device FoundationModels is unavailable. You can still run safe commands like 'open apple.com' or 'summarize'."))
                self.statusText = "Model unavailable"
            }
        }
    }

    private func recordAction(tool: String, summary: String, status: String) {
        let record = AgentActionRecord(toolName: tool, summary: summary, status: status)
        history.append(record)
        Task { await memory.append(record) }
    }
}
