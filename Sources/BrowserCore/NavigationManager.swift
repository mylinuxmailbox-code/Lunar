import Foundation
import Shared

/// Normalizes omnibox input into a valid URL or search query URL.
public enum NavigationManager {
    public static func resolveURL(from input: String, searchBaseURL: String = "https://duckduckgo.com/?q=") -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let direct = URL(string: trimmed), let scheme = direct.scheme?.lowercased(),
           ["https", "http", "about"].contains(scheme) {
            return direct
        }

        // Heuristic: treat host-like strings without spaces as HTTPS URLs.
        if !trimmed.contains(" ") && trimmed.contains(".") {
            return URL(string: "https://\(trimmed)")
        }

        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: searchBaseURL + encoded)
    }

    public static func isAllowedScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return ["https", "http", "about", "blob", "data", "javascript"].contains(scheme)
    }

    public static func isExternalAppScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return ["mailto", "tel", "facetime", "itms-apps", "macappstore"].contains(scheme)
    }
}
