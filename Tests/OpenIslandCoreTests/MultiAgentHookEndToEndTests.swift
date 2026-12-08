import Foundation
import Testing
@testable import OpenIslandCore

/// Spawns the real hook CLI against a real bridge server for each new agent
/// source, mirroring `HermesHookEndToEndTests`. This exercises the installed
/// command shape: `OpenIslandHooks --source <id>` with the agent's wire payload.
struct MultiAgentHookEndToEndTests {
    private var hookBinaryURL: URL {
        if let env = ProcessInfo.processInfo.environment["OPEN_ISLAND_HOOKS_BINARY"],
           FileManager.default.fileExists(atPath: env) {
            return URL(fileURLWithPath: env)
        }
        return URL(fileURLWithPath: ".build/debug/OpenIslandHooks")
    }

    private func runHook(
        _ json: String,
        source: String,
        socketPath: String,
        extraEnvironment: [String: String] = [:]
    ) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = hookBinaryURL
        process.arguments = ["--source", source]

        var environment = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "OPEN_ISLAND_SOCKET_PATH": socketPath,
        ]
        environment.merge(extraEnvironment) { _, new in new }
        process.environment = environment

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try? process.run()
        stdinPipe.fileHandleForWriting.write(Data(json.utf8))
        stdinPipe.fileHandleForWriting.closeFile()
        process.waitUntilExit()

        let stdout = String(decoding: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let stderr = String(decoding: stderrPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (process.terminationStatus, stdout, stderr)
    }

    private func waitForSession(
        _ sessionID: String,
        on server: BridgeServer,
        timeout: TimeInterval = 3
    ) -> AgentSession? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let session = server.sessionStateSnapshotForTests().sessions.first(where: { $0.id == sessionID }) {
                return session
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return server.sessionStateSnapshotForTests().sessions.first { $0.id == sessionID }
    }

    private func withBridge(
        _ body: (BridgeServer, String) throws -> Void
    ) throws {
        guard FileManager.default.isExecutableFile(atPath: hookBinaryURL.path) else {
            Issue.record("OpenIslandHooks binary not found at \(hookBinaryURL.path); build it first.")
            return
        }

        let socketURL = BridgeSocketLocation.uniqueTestURL()
        let server = BridgeServer(socketURL: socketURL)
        try server.start()
        defer { server.stop() }

        try body(server, socketURL.path)
    }

    @Test
    func antigravityStartAndStopCreateSession() throws {
        try withBridge { server, socketPath in
            let start = runHook(
                #"{"hookEventName":"SessionStart","conversationId":"e2e-ag-1","cwd":"/tmp/e2e-ag"}"#,
                source: "antigravity",
                socketPath: socketPath
            )
            #expect(start.exitCode == 0)
            #expect(start.stderr.isEmpty)

            let session = try #require(waitForSession("e2e-ag-1", on: server))
            #expect(session.tool == .antigravity)

            let stop = runHook(
                #"{"hookEventName":"Stop","conversationId":"e2e-ag-1","cwd":"/tmp/e2e-ag","terminationReason":"COMPLETED"}"#,
                source: "antigravity",
                socketPath: socketPath
            )
            #expect(stop.exitCode == 0)
            #expect(stop.stdout == "{}")
        }
    }

    @Test
    func antigravityPreToolUseAllows() throws {
        try withBridge { server, socketPath in
            let result = runHook(
                #"{"hookEventName":"PreToolUse","conversationId":"e2e-ag-2","cwd":"/tmp/e2e-ag","toolCall":{"id":"t1","name":"run_command","args":{}}}"#,
                source: "antigravity",
                socketPath: socketPath
            )
            #expect(result.exitCode == 0)
            #expect(result.stdout == #"{"decision":"allow"}"#)

            let session = try #require(waitForSession("e2e-ag-2", on: server))
            #expect(session.tool == .antigravity)
        }
    }

    @Test
    func antigravityIDEReportsDistinctTool() throws {
        try withBridge { server, socketPath in
            _ = runHook(
                #"{"hookEventName":"SessionStart","conversationId":"e2e-ag-ide","cwd":"/tmp/e2e-ag"}"#,
                source: "antigravityide",
                socketPath: socketPath
            )

            let session = try #require(waitForSession("e2e-ag-ide", on: server))
            #expect(session.tool == .antigravityIDE)
        }
    }

    @Test
    func devinAndMinimaxReuseClaudePathWithOwnTags() throws {
        try withBridge { server, socketPath in
            _ = runHook(
                #"{"hook_event_name":"SessionStart","session_id":"e2e-devin","cwd":"/tmp/e2e-devin","model":"swe"}"#,
                source: "devin",
                socketPath: socketPath
            )
            _ = runHook(
                #"{"hook_event_name":"SessionStart","session_id":"e2e-minimax","cwd":"/tmp/e2e-minimax","model":"minimax"}"#,
                source: "minimax",
                socketPath: socketPath
            )

            let devin = try #require(waitForSession("e2e-devin", on: server))
            #expect(devin.tool == .devin)

            let minimax = try #require(waitForSession("e2e-minimax", on: server))
            #expect(minimax.tool == .minimaxCode)
        }
    }

    @Test
    func t3EnvironmentTagsClaudeRunAsT3Code() throws {
        try withBridge { server, socketPath in
            _ = runHook(
                #"{"hook_event_name":"SessionStart","session_id":"e2e-t3","cwd":"/tmp/e2e-t3","model":"claude"}"#,
                source: "claude",
                socketPath: socketPath,
                extraEnvironment: ["T3CODE_HOME": "/tmp/t3-home"]
            )

            let session = try #require(waitForSession("e2e-t3", on: server))
            #expect(session.tool == .t3code)
        }
    }

    @Test
    func freebuffCreatesWorkspaceScopedSession() throws {
        try withBridge { server, socketPath in
            let result = runHook(
                #"{"hook_event_name":"PreToolUse","tool_name":"edit","tool_input":{},"cwd":"/tmp/e2e-freebuff"}"#,
                source: "freebuff",
                socketPath: socketPath
            )
            #expect(result.exitCode == 0)
            #expect(result.stdout.isEmpty, "Freebuff hooks must not write to stdout")

            let expectedID = "freebuff-\(FreebuffHookPayload.stableHash("/tmp/e2e-freebuff"))"
            let session = try #require(waitForSession(expectedID, on: server))
            #expect(session.tool == .freebuff)
        }
    }
}
