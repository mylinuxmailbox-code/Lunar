import Foundation

public enum LunarError: Error, LocalizedError, Sendable {
    case invalidURL(String)
    case metalUnavailable(String)
    case shaderCompilationFailed(String)
    case pipelineCreationFailed(String)
    case capturePermissionDenied
    case captureUnavailable(String)
    case upscalerUnavailable(String)
    case themeManifestInvalid(String)
    case themeCompilationFailed(String)
    case themeArchiveInvalid(String)
    case themeSecurityViolation(String)
    case agentModelUnavailable(String)
    case agentPermissionDenied(String)
    case agentToolFailed(String)
    case webViewUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let url): return "Invalid URL: \(url)"
        case .metalUnavailable(let reason): return "Metal unavailable: \(reason)"
        case .shaderCompilationFailed(let detail): return "Metal shader compilation failed: \(detail)"
        case .pipelineCreationFailed(let detail): return "Metal compute pipeline creation failed: \(detail)"
        case .capturePermissionDenied: return "Screen recording permission is required for ScreenCaptureKit video capture."
        case .captureUnavailable(let reason): return "Capture unavailable: \(reason)"
        case .upscalerUnavailable(let reason): return "MetalFX upscaler unavailable: \(reason)"
        case .themeManifestInvalid(let detail): return "Invalid theme manifest: \(detail)"
        case .themeCompilationFailed(let detail): return "Theme compilation failed: \(detail)"
        case .themeArchiveInvalid(let detail): return "Invalid theme archive: \(detail)"
        case .themeSecurityViolation(let detail): return "Theme security violation: \(detail)"
        case .agentModelUnavailable(let reason): return "Foundation Models unavailable: \(reason)"
        case .agentPermissionDenied(let action): return "User permission denied for action: \(action)"
        case .agentToolFailed(let detail): return "Agent tool failed: \(detail)"
        case .webViewUnavailable: return "No active web view is available."
        }
    }
}
