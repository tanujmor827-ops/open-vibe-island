import Foundation

/// Lifecycle events emitted by Google Antigravity (App and IDE).
///
/// Antigravity uses camelCase payload fields, a `conversationId` instead of a
/// `session_id`, and a `toolCall` object instead of `tool_name`/`tool_input`.
/// See `docs/agents/antigravity.md` for the documented contract.
public enum AntigravityHookEventName: String, Codable, Sendable, CaseIterable {
    case sessionStart = "SessionStart"
    case preInvocation = "PreInvocation"
    case postInvocation = "PostInvocation"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case stop = "Stop"
}

public struct AntigravityToolCall: Equatable, Codable, Sendable {
    public var id: String?
    public var name: String?
    public var args: ClaudeHookJSONValue?

    public init(id: String? = nil, name: String? = nil, args: ClaudeHookJSONValue? = nil) {
        self.id = id
        self.name = name
        self.args = args
    }
}

public struct AntigravityHookPayload: Equatable, Codable, Sendable {
    public var cwd: String
    public var hookEventName: AntigravityHookEventName
    /// Antigravity calls this `conversationId`; the bridge treats it as the session id.
    public var sessionID: String
    public var workspacePaths: [String]?
    public var transcriptPath: String?
    public var artifactDirectoryPath: String?
    public var modelName: String?
    public var lastUserInput: String?
    public var toolCall: AntigravityToolCall?
    public var stepIdx: Int?
    public var invocationNum: Int?
    public var initialNumSteps: Int?
    public var executionNum: Int?
    public var terminationReason: String?
    public var error: String?
    public var fullyIdle: Bool?
    public var continuationActive: Bool?
    public var terminalApp: String?
    public var terminalSessionID: String?
    public var terminalTTY: String?
    public var terminalTitle: String?
    /// `antigravity` or `antigravityide`; set by the hooks CLI from `--source`.
    public var hookSource: String?

    private enum CodingKeys: String, CodingKey {
        case cwd
        case hookEventName
        case sessionID = "conversationId"
        case workspacePaths
        case transcriptPath
        case artifactDirectoryPath
        case modelName
        case lastUserInput
        case toolCall
        case stepIdx
        case invocationNum
        case initialNumSteps
        case executionNum
        case terminationReason
        case error
        case fullyIdle
        case continuationActive
        case terminalApp = "terminal_app"
        case terminalSessionID = "terminal_session_id"
        case terminalTTY = "terminal_tty"
        case terminalTitle = "terminal_title"
        case hookSource = "hook_source"
    }

    public init(
        cwd: String,
        hookEventName: AntigravityHookEventName,
        sessionID: String,
        workspacePaths: [String]? = nil,
        transcriptPath: String? = nil,
        artifactDirectoryPath: String? = nil,
        modelName: String? = nil,
        lastUserInput: String? = nil,
        toolCall: AntigravityToolCall? = nil,
        stepIdx: Int? = nil,
        invocationNum: Int? = nil,
        initialNumSteps: Int? = nil,
        executionNum: Int? = nil,
        terminationReason: String? = nil,
        error: String? = nil,
        fullyIdle: Bool? = nil,
        continuationActive: Bool? = nil,
        terminalApp: String? = nil,
        terminalSessionID: String? = nil,
        terminalTTY: String? = nil,
        terminalTitle: String? = nil
    ) {
        self.cwd = cwd
        self.hookEventName = hookEventName
        self.sessionID = sessionID
        self.workspacePaths = workspacePaths
        self.transcriptPath = transcriptPath
        self.artifactDirectoryPath = artifactDirectoryPath
        self.modelName = modelName
        self.lastUserInput = lastUserInput
        self.toolCall = toolCall
        self.stepIdx = stepIdx
        self.invocationNum = invocationNum
        self.initialNumSteps = initialNumSteps
        self.executionNum = executionNum
        self.terminationReason = terminationReason
        self.error = error
        self.fullyIdle = fullyIdle
        self.continuationActive = continuationActive
        self.terminalApp = terminalApp
        self.terminalSessionID = terminalSessionID
        self.terminalTTY = terminalTTY
        self.terminalTitle = terminalTitle
    }
}

public extension AntigravityHookPayload {
    var workingDirectory: String {
        if !cwd.isEmpty {
            return cwd
        }

        return workspacePaths?.first ?? cwd
    }

    var workspaceName: String {
        WorkspaceNameResolver.workspaceName(for: workingDirectory)
    }

    var resolvedAgentTool: AgentTool {
        hookSource == "antigravityide" ? .antigravityIDE : .antigravity
    }

    var sessionTitle: String {
        "\(resolvedAgentTool.displayName) · \(workspaceName)"
    }

    var toolName: String? {
        toolCall?.name
    }

    var toolInput: ClaudeHookJSONValue? {
        toolCall?.args
    }

    var toolUseID: String? {
        toolCall?.id
    }

    var defaultJumpTarget: JumpTarget {
        JumpTarget(
            terminalApp: terminalApp ?? resolvedAgentTool.displayName,
            workspaceName: workspaceName,
            paneTitle: terminalTitle ?? "\(resolvedAgentTool.displayName) \(sessionID.prefix(8))",
            workingDirectory: workingDirectory.isEmpty ? nil : workingDirectory,
            terminalSessionID: terminalSessionID,
            terminalTTY: terminalTTY
        )
    }

    var implicitSummary: String {
        let agent = resolvedAgentTool.displayName
        switch hookEventName {
        case .sessionStart:
            return "Started \(agent) session in \(workspaceName)."
        case .preInvocation:
            return lastUserInput.flatMap { clipped($0) }.map { "Prompt: \($0)" }
                ?? "\(agent) started a new turn in \(workspaceName)."
        case .postInvocation:
            return "\(agent) finished a model invocation in \(workspaceName)."
        case .preToolUse:
            return toolName.map { "Running \($0)" }
                ?? "Running \(agent) tool"
        case .postToolUse:
            if let error, !error.isEmpty {
                return "\(toolName ?? "\(agent) tool") failed: \(clipped(error) ?? error)"
            }
            return toolName.map { "\($0) finished." }
                ?? "\(agent) tool finished."
        case .stop:
            return "\(agent) completed a turn in \(workspaceName)."
        }
    }

    var isFailure: Bool {
        guard let error else {
            return false
        }
        return !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func clipped(_ value: String?, limit: Int = 200) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        guard trimmed.count > limit else {
            return trimmed
        }
        return String(trimmed.prefix(limit)) + "…"
    }
}

/// Builds the stdout Antigravity expects from a hook.
///
/// Only `PreToolUse` has a required `decision`; Open Island observes the tool
/// and lets Antigravity's own permission flow decide. Every other event
/// acknowledges with an empty object.
public enum AntigravityHookOutputEncoder {
    public static func standardOutput(for payload: AntigravityHookPayload) -> Data? {
        switch payload.hookEventName {
        case .preToolUse:
            return Data(#"{"decision":"allow"}"#.utf8)
        case .sessionStart, .preInvocation, .postInvocation, .postToolUse, .stop:
            return Data("{}".utf8)
        }
    }
}
