import Foundation
import Shared
#if canImport(FoundationModels)
import FoundationModels
#endif

public final class FoundationModelProvider: Sendable {
    public init() {}

    public var isAvailable: Bool {
        #if canImport(FoundationModels)
        return SystemLanguageModel.default.availability == .available
        #else
        return false
        #endif
    }

    public func respond(instructions: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        guard SystemLanguageModel.default.availability == .available else {
            throw LunarError.agentModelUnavailable("Apple Intelligence model is not currently available on this Mac.")
        }
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: prompt)
        return response.content
        #else
        throw LunarError.agentModelUnavailable("FoundationModels framework is unavailable in this SDK.")
        #endif
    }
}
