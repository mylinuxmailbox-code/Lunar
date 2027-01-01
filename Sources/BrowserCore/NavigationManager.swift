import Foundation
import Shared

/// Normalizes omnibox input into a valid URL or search query URL.
public enum NavigationManager {
    private static let queryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        // Encode &, +, =, #, ? so queries like "C++" or "a & b" are never truncated or mangled.
        set.remove(charactersIn: "&+=#?")
        return set
    }()

    public static func resolveURL(from input: String, searchBaseURL: String = "https://duckduckgo.com/?q=") -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("file://") {
            return URL(string: trimmed)
        }

        if let direct = URL(string: trimmed), let scheme = direct.scheme?.lowercased(),
           ["https", "http", "about"].contains(scheme) {
            return direct
        }

        // Localhost & private IP addresses default to http://
        if !trimmed.contains(" ") {
            if lower == "localhost" || lower.hasPrefix("localhost:") || lower.hasPrefix("localhost/")
                || lower.hasPrefix("127.") || lower.hasPrefix("192.168.") || lower.hasPrefix("10.")
                || lower.hasPrefix("[::1]") {
                return URL(string: "http://\(trimmed)")
            }
            if looksLikePublicDomain(trimmed) {
                return URL(string: "https://\(trimmed)")
            }
        }

        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: queryValueAllowed) else {
            return nil
        }
        return URL(string: searchBaseURL + encoded)
    }

    private static func looksLikePublicDomain(_ raw: String) -> Bool {
        guard raw.contains("."), !raw.hasSuffix(".") else { return false }
        let hostPart = raw.split(separator: "/", maxSplits: 1).first
            .map(String.init)?
            .split(separator: ":", maxSplits: 1).first
            .map { String($0).lowercased() } ?? ""
        guard let tld = hostPart.split(separator: ".").last.map(String.init),
              tld.count >= 2,
              tld.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return false
        }
        let codeExts: Set<String> = ["js", "ts", "rs", "py", "cpp", "hpp", "swift", "kt", "json", "md"]
        return !codeExts.contains(tld)
    }

    public static func isAllowedScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return ["https", "http", "about", "file", "blob", "data", "javascript"].contains(scheme)
    }

    public static func isExternalAppScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return ["mailto", "tel", "facetime", "itms-apps", "macappstore"].contains(scheme)
    }
}
