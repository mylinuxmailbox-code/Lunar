import Foundation

public struct AgentActionRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let toolName: String
    public let summary: String
    public let status: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), toolName: String, summary: String, status: String) {
        self.id = id
        self.timestamp = timestamp
        self.toolName = toolName
        self.summary = summary
        self.status = status
    }
}

public actor AgentMemory {
    private var records: [AgentActionRecord] = []
    private let maxRecords = 100

    public init() {}

    public func append(_ record: AgentActionRecord) {
        records.append(record)
        if records.count > maxRecords {
            records.removeFirst(records.count - maxRecords)
        }
    }

    public func history() -> [AgentActionRecord] {
        records
    }

    public func clear() {
        records.removeAll()
    }
}
