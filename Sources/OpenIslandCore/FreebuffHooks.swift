import Foundation

/// Freebuff desktop only exposes `PreToolUse` / `PostToolUse` to user hooks.
/// The stdin envelope has no `session_id`, so Open Island derives a stable id
/// from the workspace root and correlates every tool call in that workspace.
public enum FreebuffHookEventName: String, Codable, Sendable, CaseIterable {
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
}

public struct FreebuffHookPayload: Equatable, Codable, Sendable {
    public var cwd: String
    public var hookEventName: FreebuffHookEventName
    public var sessionID: String?
    public var toolName: String?
    public var toolInput: ClaudeHookJSONValue?
    public var toolResponse: ClaudeHookJSONValue?
    public var toolUseID: String?
    public var terminalApp: String?
    public var terminalSessionID: String?
    public var terminalTTY: String?
    public var terminalTitle: String?
    public var hookSource: String?

    private enum CodingKeys: String, CodingKey {
        case cwd
        case hookEventName = "hook_event_name"
        case sessionID = "session_id"
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case toolResponse = "tool_response"
        case toolUseID = "tool_use_id"
        case terminalApp = "terminal_app"
        case terminalSessionID = "terminal_session_id"
        case terminalTTY = "terminal_tty"
        case terminalTitle = "terminal_title"
        case hookSource = "hook_source"
    }

    public init(
        cwd: String,
        hookEventName: FreebuffHookEventName,
        sessionID: String? = nil,
        toolName: String? = nil,
        toolInput: ClaudeHookJSONValue? = nil,
        toolResponse: ClaudeHookJSONValue? = nil,
        toolUseID: String? = nil,
        terminalApp: String? = nil,
        terminalSessionID: String? = nil,
        terminalTTY: String? = nil,
        terminalTitle: String? = nil
    ) {
        self.cwd = cwd
        self.hookEventName = hookEventName
        self.sessionID = sessionID
        self.toolName = toolName
        self.toolInput = toolInput
        self.toolResponse = toolResponse
        self.toolUseID = toolUseID
        self.terminalApp = terminalApp
        self.terminalSessionID = terminalSessionID
        self.terminalTTY = terminalTTY
        self.terminalTitle = terminalTitle
    }
}

public extension FreebuffHookPayload {
    var workingDirectory: String {
        cwd
    }

    var workspaceName: String {
        WorkspaceNameResolver.workspaceName(for: workingDirectory)
    }

    /// Uses the hook's `session_id` when present; otherwise derives a stable
    /// per-workspace identifier so every tool call in one folder updates the
    /// same session row.
    var resolvedSessionID: String {
        if let sessionID, !sessionID.isEmpty {
            return sessionID
        }

        return "freebuff-\(Self.stableHash(workingDirectory))"
    }

    var sessionTitle: String {
        "Freebuff · \(workspaceName)"
    }

    var defaultJumpTarget: JumpTarget {
        JumpTarget(
            terminalApp: terminalApp ?? "Freebuff",
            workspaceName: workspaceName,
            paneTitle: terminalTitle ?? "Freebuff \(resolvedSessionID.prefix(8))",
            workingDirectory: workingDirectory.isEmpty ? nil : workingDirectory,
            terminalSessionID: terminalSessionID,
            terminalTTY: terminalTTY
        )
    }

    var implicitSummary: String {
        switch hookEventName {
        case .preToolUse:
            return toolName.map { "Running \($0)" } ?? "Running Freebuff tool"
        case .postToolUse:
            return toolName.map { "\($0) finished." } ?? "Freebuff tool finished."
        }
    }

    /// FNV-1a 64-bit, hex encoded. Stable across processes, unlike `Hasher`.
    static func stableHash(_ value: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}
