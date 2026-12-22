import Foundation

public struct AgentToolDescriptor: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let description: String
    public let riskLevel: AgentRiskLevel

    public init(name: String, description: String, riskLevel: AgentRiskLevel = .safe) {
        self.name = name
        self.description = description
        self.riskLevel = riskLevel
    }
}

public final class AgentToolRegistry: Sendable {
    public let tools: [AgentToolDescriptor]

    public init() {
        self.tools = [
            .init(name: "NavigateToURL", description: "Open a validated http/https URL in the active tab.", riskLevel: .safe),
            .init(name: "SearchWeb", description: "Search the web using the configured default search engine.", riskLevel: .safe),
            .init(name: "ExtractPageContent", description: "Extract visible text from the active tab for local summarization.", riskLevel: .safe),
            .init(name: "SummarizePage", description: "Summarize the active tab locally on-device.", riskLevel: .safe),
            .init(name: "CreateTab", description: "Open a new browser tab.", riskLevel: .safe),
            .init(name: "SwitchTab", description: "Switch focus to an open tab.", riskLevel: .safe),
            .init(name: "CloseTab", description: "Close a browser tab (requires confirmation).", riskLevel: .requiresConfirmation),
            .init(name: "ClickElement", description: "Click a page element (requires confirmation).", riskLevel: .requiresConfirmation),
            .init(name: "FillFormField", description: "Fill a form field (requires confirmation).", riskLevel: .requiresConfirmation),
            .init(name: "ScrollPage", description: "Scroll the active page up or down.", riskLevel: .safe)
        ]
    }

    public func descriptor(named name: String) -> AgentToolDescriptor? {
        tools.first(where: { $0.name == name })
    }
}
