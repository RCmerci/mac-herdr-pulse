import Foundation

struct HerdrCLI: Sendable {
    private let executable: URL?
    private let environment: [String: String]

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        var environment = environment
        environment["HERDR_SOCKET_PATH"] = environment["HERDR_SOCKET_PATH"] ?? HerdrClient.defaultPath
        self.environment = environment
        let directories = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let paths = [environment["HERDR_BIN_PATH"]].compactMap { $0 }
            + (directories + ["/opt/homebrew/bin", "/usr/local/bin"]).map { $0 + "/herdr" }
        executable = paths.first(where: FileManager.default.isExecutableFile(atPath:))
            .map { URL(fileURLWithPath: $0) }
    }

    func profiles() async throws -> [MachineProfile] {
        let data = try await run(["machine", "list", "--json"])
        return try JSONDecoder().decode([MachineProfile].self, from: data)
    }

    func snapshot(id: String) async throws -> Snapshot {
        let data = try await run(["--machine", id, "api", "snapshot"])
        return try Snapshot.decode(data)
    }

    func focus(_ target: AgentTarget) async throws {
        let prefix: [String]
        switch target.machine {
        case .local: prefix = []
        case .remote(let id): prefix = ["--machine", id]
        }
        let data = try await run(prefix + ["agent", "focus", target.paneID])
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let agent = try decoder.decode(FocusResponse.self, from: data).result.agent
        guard agent.focused, agent.paneId == target.paneID else { throw POSIXError(.ENOENT) }
    }

    func showTerminal() async throws {
        let processes = try await run(["-x", "herdr"], tool: "/usr/bin/pgrep")
        let pids = String(decoding: processes, as: UTF8.self).split(separator: "\n").map(String.init)
        let script = """
        on run pids
            if application id "com.mitchellh.ghostty" is not running then error "Ghostty is not running"
            tell application id "com.mitchellh.ghostty"
                set targetTerminal to missing value
                repeat with t in terminals
                    if (pid of t as text) is in pids then
                        if targetTerminal is not missing value then error "Multiple Herdr terminals"
                        set targetTerminal to contents of t
                    end if
                end repeat
                if targetTerminal is missing value then error "No Herdr terminal"
                focus targetTerminal
                activate
            end tell
        end run
        """
        try Task.checkCancellation()
        _ = try await run(["-e", script] + pids, tool: "/usr/bin/osascript")
    }

    private func run(_ arguments: [String], tool: String? = nil) async throws -> Data {
        guard let executable = tool.map({ URL(fileURLWithPath: $0) }) ?? executable else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                let pipe = Pipe()
                process.executableURL = executable
                process.arguments = arguments
                process.environment = environment
                process.standardInput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                process.standardOutput = pipe
                do {
                    try process.run()
                    let timeout = DispatchWorkItem {
                        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                    }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: timeout)
                    defer { timeout.cancel() }
                    let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else { throw POSIXError(.ENOTCONN) }
                    continuation.resume(returning: data)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private struct FocusResponse: Decodable {
    let result: Result

    struct Result: Decodable {
        let agent: FocusedAgent
    }

    struct FocusedAgent: Decodable {
        let paneId: String
        let focused: Bool
    }
}
