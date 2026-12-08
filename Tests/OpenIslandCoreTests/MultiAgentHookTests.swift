import Foundation
import Testing
@testable import OpenIslandCore

struct AntigravityHookPayloadTests {
    private func decode(_ json: String) throws -> AntigravityHookPayload {
        try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(json.utf8))
    }

    @Test
    func decodesCamelCaseEnvelope() throws {
        let payload = try decode("""
        {
          "hookEventName": "PreToolUse",
          "conversationId": "conv-123",
          "cwd": "/tmp/project",
          "workspacePaths": ["/tmp/project"],
          "transcriptPath": "/tmp/transcript.jsonl",
          "lastUserInput": "Fix the build",
          "toolCall": { "id": "call-1", "name": "run_command", "args": { "command": "swift build" } },
          "stepIdx": 2
        }
        """)

        #expect(payload.hookEventName == .preToolUse)
        #expect(payload.sessionID == "conv-123")
        #expect(payload.toolName == "run_command")
        #expect(payload.toolUseID == "call-1")
        #expect(payload.workingDirectory == "/tmp/project")
        #expect(payload.workspaceName == "project")
    }

    @Test
    func mapsHookSourceToAgentTool() throws {
        var payload = try decode("""
        { "hookEventName": "Stop", "conversationId": "c", "cwd": "/tmp/p" }
        """)
        #expect(payload.resolvedAgentTool == .antigravity)

        payload.hookSource = "antigravityide"
        #expect(payload.resolvedAgentTool == .antigravityIDE)
    }

    @Test
    func rejectsUnknownEvent() {
        #expect(throws: (any Error).self) {
            try decode("""
            { "hookEventName": "Unknown", "conversationId": "c", "cwd": "/tmp/p" }
            """)
        }
    }

    @Test
    func preToolUseAllowsAndOthersAcknowledge() throws {
        let preTool = try decode("""
        { "hookEventName": "PreToolUse", "conversationId": "c", "cwd": "/tmp/p", "toolCall": { "name": "x" } }
        """)
        let stop = try decode("""
        { "hookEventName": "Stop", "conversationId": "c", "cwd": "/tmp/p" }
        """)

        let allowed = try #require(AntigravityHookOutputEncoder.standardOutput(for: preTool))
        #expect(String(decoding: allowed, as: UTF8.self) == #"{"decision":"allow"}"#)

        let acknowledged = try #require(AntigravityHookOutputEncoder.standardOutput(for: stop))
        #expect(String(decoding: acknowledged, as: UTF8.self) == "{}")
    }
}

struct FreebuffHookPayloadTests {
    private func decode(_ json: String) throws -> FreebuffHookPayload {
        try JSONDecoder().decode(FreebuffHookPayload.self, from: Data(json.utf8))
    }

    @Test
    func derivesStableSessionIDWithoutSessionField() throws {
        let first = try decode("""
        { "hook_event_name": "PreToolUse", "tool_name": "edit", "tool_input": {}, "cwd": "/tmp/project" }
        """)
        let second = try decode("""
        { "hook_event_name": "PostToolUse", "tool_name": "edit", "tool_input": {}, "cwd": "/tmp/project" }
        """)
        let other = try decode("""
        { "hook_event_name": "PreToolUse", "tool_name": "edit", "tool_input": {}, "cwd": "/tmp/other" }
        """)

        #expect(first.resolvedSessionID == second.resolvedSessionID)
        #expect(first.resolvedSessionID != other.resolvedSessionID)
        #expect(first.resolvedSessionID.hasPrefix("freebuff-"))
    }

    @Test
    func prefersExplicitSessionID() throws {
        let payload = try decode("""
        { "hook_event_name": "PreToolUse", "session_id": "explicit", "tool_name": "edit", "cwd": "/tmp/project" }
        """)

        #expect(payload.resolvedSessionID == "explicit")
    }

    @Test
    func rejectsUnknownEvent() {
        #expect(throws: (any Error).self) {
            try decode("""
            { "hook_event_name": "SessionStart", "cwd": "/tmp/project" }
            """)
        }
    }
}

struct CompatibleHookInstallerTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("compatible-hook-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeHooksBinary(in directory: URL) throws -> URL {
        let binaryURL = directory
            .appendingPathComponent("bin", isDirectory: true)
            .appendingPathComponent(ManagedHooksBinary.binaryName)
        try FileManager.default.createDirectory(
            at: binaryURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binaryURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: binaryURL.path
        )
        return binaryURL
    }

    @Test
    func devinInstallPreservesUserHooksAndIsIdempotent() throws {
        let home = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }

        let configDirectory = home.appendingPathComponent(".config/devin", isDirectory: true)
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        let configURL = configDirectory.appendingPathComponent("config.json")
        let existing = """
        {
          "version": 1,
          "hooks": {
            "SessionStart": [
              { "hooks": [{ "type": "command", "command": "echo user-hook" }] }
            ]
          },
          "unrelated": true
        }
        """
        try Data(existing.utf8).write(to: configURL)

        let binary = try makeHooksBinary(in: home)
        let manager = CompatibleHookInstallationManager(
            profile: CompatibleHookProfiles.devin(homeDirectory: home),
            managedHooksBinaryURL: binary
        )

        try manager.install(hooksBinaryURL: binary)
        try manager.install(hooksBinaryURL: binary)

        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as? [String: Any]
        )
        #expect(object["unrelated"] as? Bool == true)
        #expect(object["version"] as? Int == 1)

        let hooks = try #require(object["hooks"] as? [String: Any])
        let sessionStart = try #require(hooks["SessionStart"] as? [[String: Any]])
        #expect(sessionStart.count == 2, "user group + exactly one managed group")

        let managedCommands = sessionStart
            .compactMap { ($0["hooks"] as? [[String: Any]])?.first?["command"] as? String }
            .filter { $0.contains("OpenIslandHooks") || $0.contains("openisland") }
        #expect(managedCommands.count == 1)

        #expect(try manager.status().managedHooksPresent)
        _ = try manager.uninstall()

        let afterObject = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as? [String: Any]
        )
        let afterHooks = try #require(afterObject["hooks"] as? [String: Any])
        let afterSessionStart = try #require(afterHooks["SessionStart"] as? [[String: Any]])
        #expect(afterSessionStart.count == 1)
        #expect(!(try manager.status().managedHooksPresent))
    }

    @Test
    func minimaxSetsEnabledAndSixHundredPermissions() throws {
        let home = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }

        let binary = try makeHooksBinary(in: home)
        let profile = CompatibleHookProfiles.minimax(homeDirectory: home)
        let manager = CompatibleHookInstallationManager(profile: profile, managedHooksBinaryURL: binary)

        try manager.install(hooksBinaryURL: binary)

        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: profile.configURL)) as? [String: Any]
        )
        #expect(object["enabled"] as? Bool == true)

        let attributes = try FileManager.default.attributesOfItem(atPath: profile.configURL.path)
        let permissions = try #require(attributes[.posixPermissions] as? NSNumber)
        #expect(permissions.intValue == 0o600)

        let hooks = try #require(object["hooks"] as? [String: Any])
        #expect(hooks.keys.contains("PostCompact"))
    }

    @Test
    func freebuffOnlyInstallsToolLifecycleEvents() throws {
        let home = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }

        let binary = try makeHooksBinary(in: home)
        let profile = CompatibleHookProfiles.freebuff(homeDirectory: home)
        let manager = CompatibleHookInstallationManager(profile: profile, managedHooksBinaryURL: binary)

        try manager.install(hooksBinaryURL: binary)

        let object = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: profile.configURL)) as? [String: Any]
        )
        let hooks = try #require(object["hooks"] as? [String: Any])
        #expect(Set(hooks.keys) == ["PreToolUse", "PostToolUse"])
    }
}

struct AntigravityHookInstallerTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("antigravity-hook-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test
    func installPreservesOtherContainersAndUninstallKeepsThem() throws {
        let home = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }

        let configDirectory = home.appendingPathComponent(".gemini/config", isDirectory: true)
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        let configURL = configDirectory.appendingPathComponent("hooks.json")
        let existing = """
        {
          "other-tool": {
            "SessionStart": [{ "type": "command", "command": "echo other" }]
          }
        }
        """
        try Data(existing.utf8).write(to: configURL)

        let binary = home.appendingPathComponent("OpenIslandHooks")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)

        let profile = AntigravityHookProfile.app(homeDirectory: home)
        let manager = AntigravityHookInstallationManager(profile: profile, managedHooksBinaryURL: binary)

        try manager.install(hooksBinaryURL: binary)

        let installed = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as? [String: Any]
        )
        #expect(installed["other-tool"] != nil)
        let group = try #require(installed[AntigravityHookInstaller.hookName] as? [String: Any])
        #expect(group["SessionStart"] != nil)
        #expect(group["PreToolUse"] != nil)
        #expect(group["preToolUse"] == nil, "events keep Antigravity's PascalCase names")
        #expect(try manager.status().managedHooksPresent)

        _ = try manager.uninstall()

        let after = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: configURL)) as? [String: Any]
        )
        #expect(after["other-tool"] != nil)
        #expect(after[AntigravityHookInstaller.hookName] == nil)
    }

    @Test
    func ideProfileUsesSeparateDirectory() {
        let home = URL(fileURLWithPath: "/tmp/home")
        let app = AntigravityHookProfile.app(homeDirectory: home)
        let ide = AntigravityHookProfile.ide(homeDirectory: home)

        #expect(app.configURL.path == "/tmp/home/.gemini/config/hooks.json")
        #expect(ide.configURL.path == "/tmp/home/.gemini/antigravity-ide/hooks.json")
        #expect(app.hookSource != ide.hookSource)
    }
}
