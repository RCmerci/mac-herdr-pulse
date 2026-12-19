import Foundation

struct MachineProfile: Decodable, Sendable {
    let id: String
    let label: String
    let enabled: Bool
}

enum Connection: Equatable, Sendable {
    case connecting, disconnected, disabled
    case online(Snapshot)

    var agents: [Agent] {
        if case .online(let snapshot) = self { return snapshot.agents }
        return []
    }
}

struct Machine: Equatable, Identifiable, Sendable {
    enum ID: Hashable, Sendable {
        case local
        case remote(String)
    }

    let id: ID
    let label: String
    var connection: Connection
}

struct AgentTarget: Equatable, Sendable {
    let machine: Machine.ID
    let paneID: Agent.ID
}

struct Fleet: Equatable, Sendable {
    var machines = [Machine(id: .local, label: "Local", connection: .connecting)]
    var discoveryFailed = false

    mutating func updateProfiles(_ profiles: [MachineProfile]) {
        let existing = Dictionary(uniqueKeysWithValues: machines.map { ($0.id, $0.connection) })
        machines = [machines[0]] + profiles.map { profile in
            let id = Machine.ID.remote(profile.id)
            let previous = existing[id] ?? .connecting
            let active = previous == .disabled ? Connection.connecting : previous
            return Machine(id: id, label: profile.label, connection: profile.enabled ? active : .disabled)
        }
        discoveryFailed = false
    }

    var total: Snapshot {
        Snapshot(agents: machines.flatMap { $0.connection.agents })
    }

    var hasData: Bool {
        machines.contains { if case .online = $0.connection { true } else { false } }
    }

    var isConnecting: Bool { machines.contains { $0.connection == .connecting } }

    var unavailable: [String] {
        machines.filter { $0.connection == .disconnected }.map(\.label)
    }

    var description: String {
        var parts = hasData ? total.counts.map { "\($0.activity.label): \($0.count)" } : []
        if isConnecting { parts.append("Connecting") }
        if !unavailable.isEmpty { parts.append("Disconnected: " + unavailable.joined(separator: ", ")) }
        if discoveryFailed { parts.append("Machine list unavailable") }
        return parts.joined(separator: ", ")
    }
}
