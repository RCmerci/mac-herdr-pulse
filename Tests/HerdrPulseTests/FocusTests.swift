import Foundation
import Testing
@testable import HerdrPulse

@Test func focusRoutesTheSamePaneBySocketOrMachineID() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let executable = directory.appending(path: "herdr")
    let script = #"""
    #!/bin/sh
    printf '%s\n' "$HERDR_SOCKET_PATH" "$@" > "$0.args"
    echo '{"result":{"agent":{"pane_id":"w7:pD","focused":true}}}'
    """#
    try script.write(to: executable, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    let cli = HerdrCLI(environment: ["HERDR_BIN_PATH": executable.path, "HERDR_SOCKET_PATH": "/tmp/my session.sock"])
    let args = directory.appending(path: "herdr.args")

    try await cli.focus(AgentTarget(machine: .local, paneID: "w7:pD"))
    #expect(try String(contentsOf: args, encoding: .utf8) == "/tmp/my session.sock\nagent\nfocus\nw7:pD\n")

    try await cli.focus(AgentTarget(machine: .remote("vm; $HOME"), paneID: "w7:pD"))
    #expect(try String(contentsOf: args, encoding: .utf8) == "/tmp/my session.sock\n--machine\nvm; $HOME\nagent\nfocus\nw7:pD\n")

    await #expect(throws: POSIXError.self) {
        try await cli.focus(AgentTarget(machine: .local, paneID: "w7:pE"))
    }
}

@Test func failedFocusDoesNotReportSuccess() async {
    let cli = HerdrCLI(environment: ["HERDR_BIN_PATH": "/usr/bin/false"])
    await #expect(throws: POSIXError.self) {
        try await cli.focus(AgentTarget(machine: .remote("vm"), paneID: "w7:pD"))
    }
}
