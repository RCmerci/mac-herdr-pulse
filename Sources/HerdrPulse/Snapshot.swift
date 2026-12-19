import Foundation

enum Activity: String, Decodable, Sendable {
    case working, blocked, idle, done, unknown

    var label: String {
        switch self {
        case .working: "Working"
        case .blocked: "Needs input"
        case .idle: "Idle"
        case .done: "Done"
        case .unknown: "Unknown"
        }
    }

    var symbol: String {
        switch self {
        case .working: "circle.dashed.inset.filled"
        case .blocked: "exclamationmark.circle.fill"
        case .idle: "circle"
        case .done: "checkmark.circle"
        case .unknown: "questionmark.circle"
        }
    }
}

struct Agent: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let workspace: String
    let task: String
    let activity: Activity
}

struct Snapshot: Equatable, Sendable {
    let agents: [Agent]

    var counts: [(activity: Activity, count: Int)] {
        let totals = agents.reduce(into: [Activity: Int]()) { counts, agent in
            let group = agent.activity == .done ? Activity.idle : agent.activity
            counts[group, default: 0] += 1
        }
        var order: [Activity] = [.working, .blocked, .idle]
        if totals[.unknown] != nil { order.append(.unknown) }
        return order.map { ($0, totals[$0, default: 0]) }
    }

    static func decode(_ data: Data) throws -> Snapshot {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let snapshot = try decoder.decode(Response.self, from: data).result.snapshot
        let workspaces = Dictionary(snapshot.workspaces.map { ($0.workspaceId, $0.label) },
                                    uniquingKeysWith: { _, last in last })
        let agents = snapshot.agents.map { entry in
            let kind = entry.displayAgent ?? entry.agent ?? "Agent"
            let name = entry.name ?? "\(kind) · \(entry.paneId)"
            let title = [entry.title, entry.terminalTitleStripped, entry.terminalTitle]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            return Agent(id: entry.paneId, name: name,
                         workspace: workspaces[entry.workspaceId] ?? entry.workspaceId,
                         task: title ?? entry.paneId, activity: entry.agentStatus)
        }
        return Snapshot(agents: agents)
    }
}

private struct Response: Decodable {
    let result: Result

    struct Result: Decodable {
        let snapshot: Session
    }

    struct Session: Decodable {
        let workspaces: [Workspace]
        let agents: [Entry]
    }

    struct Workspace: Decodable {
        let workspaceId: String
        let label: String
    }

    struct Entry: Decodable {
        let paneId: String
        let workspaceId: String
        let name: String?
        let agent: String?
        let displayAgent: String?
        let title: String?
        let terminalTitleStripped: String?
        let terminalTitle: String?
        let agentStatus: Activity
    }
}
