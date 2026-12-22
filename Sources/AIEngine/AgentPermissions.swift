import Foundation

public enum AgentRiskLevel: String, Codable, Sendable {
    case safe
    case requiresConfirmation
    case blocked
}

/// Permission gate enforcing explicit user approval for sensitive browser automation actions.
public enum AgentPermissions {
    public static let sensitiveTools: Set<String> = [
        "ClickElement",
        "FillFormField",
        "SubmitForm",
        "DownloadFile",
        "CloseTab"
    ]

    public static func riskLevel(forTool name: String, urlString: String? = nil) -> AgentRiskLevel {
        if let urlString, let url = URL(string: urlString), let scheme = url.scheme?.lowercased(),
           !["https", "http", "about"].contains(scheme) {
            return .blocked
        }
        if sensitiveTools.contains(name) {
            return .requiresConfirmation
        }
        return .safe
    }
}
