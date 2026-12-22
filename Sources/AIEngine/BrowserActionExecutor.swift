import BrowserCore
import Foundation
import Shared

@MainActor
public final class BrowserActionExecutor {
    private let browserController: BrowserController

    public init(browserController: BrowserController) {
        self.browserController = browserController
    }

    public func execute(tool: String, argument: String, approvedByUser: Bool) async throws -> String {
        let risk = AgentPermissions.riskLevel(forTool: tool, urlString: tool == "NavigateToURL" ? argument : nil)
        if risk == .blocked {
            throw LunarError.agentPermissionDenied("Blocked unsafe URL scheme in \(tool)")
        }
        if risk == .requiresConfirmation && !approvedByUser {
            throw LunarError.agentPermissionDenied(tool)
        }

        switch tool {
        case "NavigateToURL":
            guard let url = NavigationManager.resolveURL(from: argument, searchBaseURL: browserController.settings.defaultSearchEngineURL) else {
                throw LunarError.invalidURL(argument)
            }
            browserController.navigate(to: url.absoluteString)
            return "Navigated to \(url.absoluteString)"

        case "SearchWeb":
            browserController.navigate(to: argument)
            return "Searched for '\(argument)'"

        case "CreateTab":
            let tab = browserController.openNewTab(urlString: argument.isEmpty ? "https://duckduckgo.com/" : argument)
            return "Opened new tab \(tab.id.uuidString.prefix(8))"

        case "ExtractPageContent":
            let text = await browserController.extractActivePageText()
            return text.isEmpty ? "No readable text found." : text

        case "ScrollPage":
            let dy = argument.lowercased() == "up" ? -500 : 500
            _ = try? await browserController.activeWebView?.evaluateJavaScript("window.scrollBy(0, \(dy));")
            return "Scrolled page \(dy > 0 ? "down" : "up")"

        case "CloseTab":
            if let id = browserController.tabManager.activeTabID {
                browserController.closeTab(id: id)
                return "Closed active tab"
            }
            return "No active tab to close"

        default:
            throw LunarError.agentToolFailed("Unsupported tool '\(tool)'")
        }
    }
}
