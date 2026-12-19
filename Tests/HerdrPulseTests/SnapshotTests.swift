import Foundation
import Testing
@testable import HerdrPulse

private func response(_ agents: String) -> Data {
    Data("""
    {"id":"pulse","result":{"type":"session_snapshot","snapshot":{
      "workspaces":[{"workspace_id":"w1","label":"Orbit"}],
      "agents":[\(agents)]
    }}}
    """.utf8)
}

@Test func decodesWorkspaceAndTask() throws {
    let snapshot = try Snapshot.decode(response("""
    {"name":"atlas","pane_id":"w1:p2","workspace_id":"w1","agent_status":"blocked",
     "title":"Approve migration","terminal_title_stripped":"Codex","agent":"codex"},
    {"pane_id":"w1:p3","workspace_id":"w1","agent_status":"working",
     "terminal_title_stripped":"Build filters","agent":"codex"}
    """))
    #expect(snapshot.agents == [
        Agent(id: "w1:p2", name: "atlas", workspace: "Orbit", task: "Approve migration", activity: .blocked),
        Agent(id: "w1:p3", name: "codex · w1:p3", workspace: "Orbit", task: "Build filters", activity: .working)
    ])
    #expect(snapshot.counts.map(\.count) == [1, 1, 0])
}

@Test func countsDoneAsIdleAndDistinguishesUnknown() throws {
    let statuses = ["working", "blocked", "working", "idle", "done", "unknown"]
    let entries = statuses.enumerated().map { index, status in
        #"{"pane_id":"p\#(index)","workspace_id":"w1","agent_status":"\#(status)"}"#
    }
    let snapshot = try Snapshot.decode(response(entries.joined(separator: ",")))
    #expect(snapshot.agents[4].activity == .done)
    #expect(snapshot.counts.map(\.activity) == [.working, .blocked, .idle, .unknown])
    #expect(snapshot.counts.map(\.count) == [2, 1, 2, 1])
}

@Test func distinguishesEmptySessionFromError() throws {
    let snapshot = try Snapshot.decode(response(""))
    #expect(snapshot.counts.map(\.count) == [0, 0, 0])
    #expect(throws: DecodingError.self) {
        try Snapshot.decode(Data(#"{"error":{"message":"Unavailable"}}"#.utf8))
    }
}

@Test func unavailableSocketFails() async {
    let client = HerdrClient(path: "/tmp/\(UUID()).sock")
    await #expect(throws: POSIXError.self) { try await client.fetch() }
}
