import Foundation
import Testing
@testable import HerdrPulse

private func online(_ activity: Activity) -> Connection {
    .online(Snapshot(agents: [
        Agent(id: "w1:p1", name: "atlas", workspace: "Orbit", task: "Test", activity: activity)
    ]))
}

@Test func identicalPaneIDsFromDifferentMachinesCountSeparately() throws {
    var fleet = Fleet()
    let profiles = try JSONDecoder().decode([MachineProfile].self, from: Data("""
    [{"id":"one","label":"VM","enabled":true,"selected":false},
     {"id":"two","label":"Studio","enabled":true,"selected":true}]
    """.utf8))
    fleet.updateProfiles(profiles)
    fleet.machines[0].connection = online(.working)
    fleet.machines[1].connection = online(.blocked)
    fleet.machines[2].connection = online(.done)
    #expect(fleet.total.counts.map(\.count) == [1, 1, 1])
    #expect(fleet.machines.map(\.label) == ["Local", "VM", "Studio"])
    fleet.machines[1].connection = .disconnected
    #expect(fleet.unavailable == ["VM"])
    #expect(fleet.total.counts.map(\.count) == [1, 0, 1])
    #expect(fleet.hasData)
    fleet.machines[0].connection = .disconnected
    #expect(fleet.total.counts.map(\.count) == [0, 0, 1])
    fleet.machines[2].connection = .disconnected
    #expect(!fleet.hasData)
}

@Test func profilesTrackRenamesRemovalAndEnablementByID() {
    var fleet = Fleet()
    let vm = MachineProfile(id: "one", label: "VM", enabled: true)
    fleet.updateProfiles([vm, MachineProfile(id: "two", label: "Studio", enabled: true)])
    fleet.machines[1].connection = online(.idle)
    fleet.machines[2].connection = online(.working)
    fleet.updateProfiles([MachineProfile(id: "one", label: "Renamed", enabled: true)])
    #expect(fleet.machines.map(\.label) == ["Local", "Renamed"])
    #expect(fleet.total.counts.map(\.count) == [0, 0, 1])
    fleet.updateProfiles([MachineProfile(id: "one", label: "VM", enabled: false)])
    #expect(fleet.machines[1].connection == .disabled)
    #expect(fleet.total.agents.isEmpty)
    fleet.updateProfiles([vm])
    #expect(fleet.machines[1].connection == .connecting)
    fleet.updateProfiles([])
    #expect(fleet.machines.map(\.id) == [.local])
}
