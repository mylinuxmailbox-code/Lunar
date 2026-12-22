import AIEngine
import BrowserCore
import Foundation
import Shared
import Testing

@Suite("AIEngine Tests")
struct AIEngineTests {

    @Test("AgentPermissions classifies safe, confirmation-required, and blocked actions")
    func permissionClassification() {
        #expect(AgentPermissions.riskLevel(forTool: "NavigateToURL", urlString: "https://apple.com") == .safe)
        #expect(AgentPermissions.riskLevel(forTool: "NavigateToURL", urlString: "file:///etc/passwd") == .blocked)
        #expect(AgentPermissions.riskLevel(forTool: "ClickElement") == .requiresConfirmation)
        #expect(AgentPermissions.riskLevel(forTool: "FillFormField") == .requiresConfirmation)
        #expect(AgentPermissions.riskLevel(forTool: "CloseTab") == .requiresConfirmation)
    }

    @Test("AgentToolRegistry registers core browser automation tools")
    func toolRegistryCompleteness() {
        let registry = AgentToolRegistry()
        #expect(registry.descriptor(named: "NavigateToURL") != nil)
        #expect(registry.descriptor(named: "SummarizePage") != nil)
        #expect(registry.descriptor(named: "ExtractPageContent") != nil)
        #expect(registry.descriptor(named: "CloseTab")?.riskLevel == .requiresConfirmation)
    }

    @Test("AgentMemory records and bounds action history")
    func agentMemoryBounds() async {
        let memory = AgentMemory()
        for i in 0..<120 {
            await memory.append(AgentActionRecord(toolName: "ScrollPage", summary: "step \(i)", status: "ok"))
        }
        let history = await memory.history()
        #expect(history.count == 100)
    }

    @Test("BrowserAgent switches AI personality modes without bypassing permissions")
    @MainActor
    func aiPersonalityModes() {
        let controller = BrowserController()
        let agent = BrowserAgent(browserController: controller)
        for mode in AIPersonality.allCases {
            agent.setPersonality(mode)
            #expect(agent.personality == mode)
            #expect(!agent.systemInstructions.isEmpty)
            #expect(AgentPermissions.riskLevel(forTool: "CloseTab") == .requiresConfirmation)
            #expect(AgentPermissions.riskLevel(forTool: "NavigateToURL", urlString: "file:///etc/passwd") == .blocked)
        }
    }
}
