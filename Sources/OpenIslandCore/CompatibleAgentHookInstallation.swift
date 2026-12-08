import Foundation

/// One lifecycle event written into a compatible agent hooks file.
public struct CompatibleHookEventSpec: Equatable, Sendable {
    public var name: String
    public var matcher: String?
    public var timeout: Int?

    public init(name: String, matcher: String? = nil, timeout: Int? = nil) {
        self.name = name
        self.matcher = matcher
        self.timeout = timeout
    }
}

public enum CompatibleHookRootValue: Equatable, Sendable {
    case bool(Bool)
    case int(Int)

    var jsonValue: Any {
        switch self {
        case let .bool(value): value
        case let .int(value): value
        }
    }
}

/// Describes an agent whose user-level hook file uses Claude Code's
/// `hooks` → `Event` → `[{ matcher?, hooks: [{ type, command, timeout? }] }]`
/// shape. Devin, MiniMax Code, and Freebuff all use this shape.
public struct CompatibleHookProfile: Equatable, Sendable {
    public var identifier: AgentIdentifier
    public var baseDirectory: URL
    public var fileName: String
    public var hookSource: String
    /// Root object key that holds the event dictionary. `nil` means the events
    /// live at the root of the file.
    public var containerKey: String?
    public var requiredRootValues: [String: CompatibleHookRootValue]
    public var eventSpecs: [CompatibleHookEventSpec]
    public var manifestFileName: String
    public var posixPermissions: Int?

    public init(
        identifier: AgentIdentifier,
        baseDirectory: URL,
        fileName: String,
        hookSource: String,
        containerKey: String? = "hooks",
        requiredRootValues: [String: CompatibleHookRootValue] = [:],
        eventSpecs: [CompatibleHookEventSpec],
        posixPermissions: Int? = nil
    ) {
        self.identifier = identifier
        self.baseDirectory = baseDirectory
        self.fileName = fileName
        self.hookSource = hookSource
        self.containerKey = containerKey
        self.requiredRootValues = requiredRootValues
        self.eventSpecs = eventSpecs
        self.manifestFileName = "open-island-\(identifier.rawValue)-hooks-install.json"
        self.posixPermissions = posixPermissions
    }

    public var configURL: URL {
        baseDirectory.appendingPathComponent(fileName)
    }

    public var manifestURL: URL {
        baseDirectory.appendingPathComponent(manifestFileName)
    }
}

public struct CompatibleHookFileMutation: Equatable, Sendable {
    public var contents: Data?
    public var changed: Bool
    public var managedHooksPresent: Bool

    public init(contents: Data?, changed: Bool, managedHooksPresent: Bool) {
        self.contents = contents
        self.changed = changed
        self.managedHooksPresent = managedHooksPresent
    }
}

public enum CompatibleHookInstallerError: Error, LocalizedError {
    case invalidJSON(fileName: String)

    public var errorDescription: String? {
        switch self {
        case let .invalidJSON(fileName):
            "The existing \(fileName) is not a valid JSON object."
        }
    }
}

public enum CompatibleHookInstaller {
    public static func hookCommand(for binaryPath: String, source: String) -> String {
        "\(shellQuote(binaryPath)) --source \(source)"
    }

    public static func install(
        profile: CompatibleHookProfile,
        existingData: Data?,
        hookCommand: String
    ) throws -> CompatibleHookFileMutation {
        var root = try loadRootObject(from: existingData, fileName: profile.fileName)

        for (key, value) in profile.requiredRootValues {
            root[key] = value.jsonValue
        }

        var events = eventsDictionary(from: root, containerKey: profile.containerKey)

        for spec in profile.eventSpecs {
            let existingGroups = events[spec.name] as? [Any] ?? []
            let cleanedGroups = sanitizeForInstall(
                groups: existingGroups,
                profile: profile,
                replacingCommand: hookCommand
            )
            events[spec.name] = cleanedGroups + [managedGroup(spec: spec, hookCommand: hookCommand)]
        }

        store(events: events, into: &root, containerKey: profile.containerKey)
        let data = try serialize(root)

        return CompatibleHookFileMutation(
            contents: data,
            changed: data != existingData,
            managedHooksPresent: true
        )
    }

    public static func uninstall(
        profile: CompatibleHookProfile,
        existingData: Data?,
        managedCommand: String?
    ) throws -> CompatibleHookFileMutation {
        guard let existingData else {
            return CompatibleHookFileMutation(contents: nil, changed: false, managedHooksPresent: false)
        }

        var root = try loadRootObject(from: existingData, fileName: profile.fileName)
        var events = eventsDictionary(from: root, containerKey: profile.containerKey)
        var mutated = false

        for spec in profile.eventSpecs {
            let existingGroups = events[spec.name] as? [Any] ?? []
            let cleanedGroups = sanitizeForUninstall(
                groups: existingGroups,
                profile: profile,
                managedCommand: managedCommand
            )

            if containsManagedHook(in: existingGroups, profile: profile, managedCommand: managedCommand) {
                mutated = true
            }

            if cleanedGroups.isEmpty {
                events.removeValue(forKey: spec.name)
            } else {
                events[spec.name] = cleanedGroups
            }
        }

        store(events: events, into: &root, containerKey: profile.containerKey)
        let contents = root.isEmpty ? nil : try serialize(root)

        return CompatibleHookFileMutation(
            contents: contents,
            changed: mutated || contents != existingData,
            managedHooksPresent: mutated
        )
    }

    public static func containsManagedHooks(
        profile: CompatibleHookProfile,
        existingData: Data?,
        managedCommand: String?
    ) throws -> Bool {
        guard let existingData else {
            return false
        }

        let root = try loadRootObject(from: existingData, fileName: profile.fileName)
        let events = eventsDictionary(from: root, containerKey: profile.containerKey)

        return events.values.contains { value in
            containsManagedHook(in: value as? [Any] ?? [], profile: profile, managedCommand: managedCommand)
        }
    }

    // MARK: - JSON helpers

    private static func loadRootObject(from data: Data?, fileName: String) throws -> [String: Any] {
        guard let data else {
            return [:]
        }

        let object = try JSONSerialization.jsonObject(with: data)
        guard let root = object as? [String: Any] else {
            throw CompatibleHookInstallerError.invalidJSON(fileName: fileName)
        }
        return root
    }

    private static func serialize(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    }

    private static func eventsDictionary(
        from root: [String: Any],
        containerKey: String?
    ) -> [String: Any] {
        guard let containerKey else {
            return root.filter { _, value in value is [Any] }
        }
        return root[containerKey] as? [String: Any] ?? [:]
    }

    private static func store(
        events: [String: Any],
        into root: inout [String: Any],
        containerKey: String?
    ) {
        guard let containerKey else {
            // Root-level events: write each event key directly.
            for key in root.keys where root[key] is [Any] {
                root.removeValue(forKey: key)
            }
            for (key, value) in events {
                root[key] = value
            }
            return
        }

        if events.isEmpty {
            root.removeValue(forKey: containerKey)
        } else {
            root[containerKey] = events
        }
    }

    private static func sanitizeForInstall(
        groups: [Any],
        profile: CompatibleHookProfile,
        replacingCommand: String
    ) -> [[String: Any]] {
        sanitize(groups: groups, profile: profile, managedCommand: replacingCommand)
    }

    private static func sanitizeForUninstall(
        groups: [Any],
        profile: CompatibleHookProfile,
        managedCommand: String?
    ) -> [[String: Any]] {
        sanitize(groups: groups, profile: profile, managedCommand: managedCommand)
    }

    private static func sanitize(
        groups: [Any],
        profile: CompatibleHookProfile,
        managedCommand: String?
    ) -> [[String: Any]] {
        groups.compactMap { item in
            guard var group = item as? [String: Any] else {
                return nil
            }

            let existingHooks = group["hooks"] as? [Any] ?? []
            let filteredHooks = existingHooks.compactMap { hook -> [String: Any]? in
                guard let hook = hook as? [String: Any] else {
                    return nil
                }
                return isManagedHook(hook, profile: profile, managedCommand: managedCommand) ? nil : hook
            }

            guard !filteredHooks.isEmpty else {
                return nil
            }

            group["hooks"] = filteredHooks
            return group
        }
    }

    private static func containsManagedHook(
        in groups: [Any],
        profile: CompatibleHookProfile,
        managedCommand: String?
    ) -> Bool {
        groups.contains { item in
            guard let group = item as? [String: Any],
                  let hooks = group["hooks"] as? [Any] else {
                return false
            }

            return hooks.contains { hook in
                guard let hook = hook as? [String: Any] else {
                    return false
                }
                return isManagedHook(hook, profile: profile, managedCommand: managedCommand)
            }
        }
    }

    private static func managedGroup(
        spec: CompatibleHookEventSpec,
        hookCommand: String
    ) -> [String: Any] {
        var hook: [String: Any] = [
            "type": "command",
            "command": hookCommand,
        ]
        if let timeout = spec.timeout {
            hook["timeout"] = timeout
        }

        var group: [String: Any] = ["hooks": [hook]]
        if let matcher = spec.matcher {
            group["matcher"] = matcher
        }
        return group
    }

    private static func isManagedHook(
        _ hook: [String: Any],
        profile: CompatibleHookProfile,
        managedCommand: String?
    ) -> Bool {
        guard let command = hook["command"] as? String else {
            return false
        }

        if let managedCommand, command == managedCommand {
            return true
        }

        return isLegacyOpenIslandCommand(command, profile: profile)
    }

    private static func isLegacyOpenIslandCommand(
        _ command: String,
        profile: CompatibleHookProfile
    ) -> Bool {
        let normalized = command.lowercased()
        guard normalized.contains("openislandhooks") || normalized.contains("vibeislandhooks") else {
            return false
        }

        return normalized.contains("--source \(profile.hookSource.lowercased())")
    }

    private static func shellQuote(_ string: String) -> String {
        guard !string.isEmpty else {
            return "''"
        }
        return "'\(string.replacingOccurrences(of: "'", with: "'\\''"))'"
    }
}

public struct CompatibleHookInstallationStatus: Equatable, Sendable {
    public var profile: CompatibleHookProfile
    public var hooksBinaryURL: URL?
    public var managedHooksPresent: Bool
    public var manifest: CompatibleHookInstallationManifest?

    public init(
        profile: CompatibleHookProfile,
        hooksBinaryURL: URL?,
        managedHooksPresent: Bool,
        manifest: CompatibleHookInstallationManifest?
    ) {
        self.profile = profile
        self.hooksBinaryURL = hooksBinaryURL
        self.managedHooksPresent = managedHooksPresent
        self.manifest = manifest
    }

    public var configURL: URL { profile.configURL }
    public var baseDirectory: URL { profile.baseDirectory }
}

public struct CompatibleHookInstallationManifest: Equatable, Codable, Sendable {
    public var hookCommand: String
    public var installedAt: Date

    public init(hookCommand: String, installedAt: Date = .now) {
        self.hookCommand = hookCommand
        self.installedAt = installedAt
    }
}

public final class CompatibleHookInstallationManager: @unchecked Sendable {
    public let profile: CompatibleHookProfile
    public let managedHooksBinaryURL: URL
    private let fileManager: FileManager

    public init(
        profile: CompatibleHookProfile,
        managedHooksBinaryURL: URL = ManagedHooksBinary.defaultURL(),
        fileManager: FileManager = .default
    ) {
        self.profile = profile
        self.managedHooksBinaryURL = managedHooksBinaryURL.standardizedFileURL
        self.fileManager = fileManager
    }

    public func status(hooksBinaryURL: URL? = nil) throws -> CompatibleHookInstallationStatus {
        let existingData = try? Data(contentsOf: profile.configURL)
        let manifest = try loadManifest()
        let resolvedBinaryURL = resolvedHooksBinaryURL(explicitURL: hooksBinaryURL)
        let managedCommand = manifest?.hookCommand
            ?? resolvedBinaryURL.map { CompatibleHookInstaller.hookCommand(for: $0.path, source: profile.hookSource) }
        let present = try CompatibleHookInstaller.containsManagedHooks(
            profile: profile,
            existingData: existingData,
            managedCommand: managedCommand
        )

        return CompatibleHookInstallationStatus(
            profile: profile,
            hooksBinaryURL: resolvedBinaryURL,
            managedHooksPresent: present,
            manifest: manifest
        )
    }

    @discardableResult
    public func install(hooksBinaryURL: URL) throws -> CompatibleHookInstallationStatus {
        try fileManager.createDirectory(at: profile.baseDirectory, withIntermediateDirectories: true)

        let existingData = try? Data(contentsOf: profile.configURL)
        let installedBinaryURL = try ManagedHooksBinary.install(
            from: hooksBinaryURL,
            to: managedHooksBinaryURL,
            fileManager: fileManager
        )
        let command = CompatibleHookInstaller.hookCommand(
            for: installedBinaryURL.path,
            source: profile.hookSource
        )
        let mutation = try CompatibleHookInstaller.install(
            profile: profile,
            existingData: existingData,
            hookCommand: command
        )

        if mutation.changed, fileManager.fileExists(atPath: profile.configURL.path) {
            try backupFile(at: profile.configURL)
        }

        if let contents = mutation.contents {
            try contents.write(to: profile.configURL, options: .atomic)
            if let permissions = profile.posixPermissions {
                try fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: profile.configURL.path)
            }
        }

        let manifest = CompatibleHookInstallationManifest(hookCommand: command)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: profile.manifestURL, options: .atomic)

        return try status(hooksBinaryURL: installedBinaryURL)
    }

    @discardableResult
    public func uninstall() throws -> CompatibleHookInstallationStatus {
        let manifest = try loadManifest()
        let existingData = try? Data(contentsOf: profile.configURL)
        let mutation = try CompatibleHookInstaller.uninstall(
            profile: profile,
            existingData: existingData,
            managedCommand: manifest?.hookCommand
        )

        if mutation.changed, fileManager.fileExists(atPath: profile.configURL.path) {
            try backupFile(at: profile.configURL)
        }

        if let contents = mutation.contents {
            try contents.write(to: profile.configURL, options: .atomic)
        } else if mutation.changed, fileManager.fileExists(atPath: profile.configURL.path) {
            try fileManager.removeItem(at: profile.configURL)
        }

        if fileManager.fileExists(atPath: profile.manifestURL.path) {
            try fileManager.removeItem(at: profile.manifestURL)
        }

        return try status()
    }

    private func loadManifest() throws -> CompatibleHookInstallationManifest? {
        guard fileManager.fileExists(atPath: profile.manifestURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: profile.manifestURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CompatibleHookInstallationManifest.self, from: data)
    }

    private func resolvedHooksBinaryURL(explicitURL: URL?) -> URL? {
        if let explicitURL {
            return explicitURL.standardizedFileURL
        }

        guard fileManager.isExecutableFile(atPath: managedHooksBinaryURL.path) else {
            return nil
        }
        return managedHooksBinaryURL
    }

    private func backupFile(at url: URL) throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let timestamp = formatter.string(from: .now).replacingOccurrences(of: ":", with: "-")
        let backupURL = url.appendingPathExtension("backup.\(timestamp)")
        if fileManager.fileExists(atPath: backupURL.path) {
            try fileManager.removeItem(at: backupURL)
        }
        try fileManager.copyItem(at: url, to: backupURL)
    }
}

public enum CompatibleHookProfiles {
    private static let claudeLifecycleEvents: [CompatibleHookEventSpec] = [
        CompatibleHookEventSpec(name: "SessionStart"),
        CompatibleHookEventSpec(name: "UserPromptSubmit"),
        CompatibleHookEventSpec(name: "PreToolUse", matcher: "*"),
        CompatibleHookEventSpec(name: "PermissionRequest", matcher: "*"),
        CompatibleHookEventSpec(name: "PostToolUse", matcher: "*"),
        CompatibleHookEventSpec(name: "SubagentStart"),
        CompatibleHookEventSpec(name: "SubagentStop"),
        CompatibleHookEventSpec(name: "Stop"),
        CompatibleHookEventSpec(name: "PreCompact"),
        CompatibleHookEventSpec(name: "SessionEnd"),
    ]

    public static func devin(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> CompatibleHookProfile {
        CompatibleHookProfile(
            identifier: .devin,
            baseDirectory: homeDirectory.appendingPathComponent(".config/devin", isDirectory: true),
            fileName: "config.json",
            hookSource: "devin",
            containerKey: "hooks",
            requiredRootValues: ["version": .int(1)],
            eventSpecs: claudeLifecycleEvents
        )
    }

    public static func minimax(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> CompatibleHookProfile {
        CompatibleHookProfile(
            identifier: .minimaxCode,
            baseDirectory: homeDirectory.appendingPathComponent(".minimax", isDirectory: true),
            fileName: "hooks.json",
            hookSource: "minimax",
            containerKey: "hooks",
            requiredRootValues: ["enabled": .bool(true)],
            eventSpecs: [
                CompatibleHookEventSpec(name: "SessionStart", timeout: 10),
                CompatibleHookEventSpec(name: "UserPromptSubmit", timeout: 10),
                CompatibleHookEventSpec(name: "PreToolUse", matcher: "*", timeout: 10),
                CompatibleHookEventSpec(name: "PermissionRequest", matcher: "*", timeout: 10),
                CompatibleHookEventSpec(name: "PostToolUse", matcher: "*", timeout: 10),
                CompatibleHookEventSpec(name: "SubagentStart", timeout: 10),
                CompatibleHookEventSpec(name: "SubagentStop", timeout: 10),
                CompatibleHookEventSpec(name: "Stop", timeout: 10),
                CompatibleHookEventSpec(name: "PreCompact", timeout: 10),
                CompatibleHookEventSpec(name: "PostCompact", timeout: 10),
                CompatibleHookEventSpec(name: "SessionEnd", timeout: 3),
            ],
            posixPermissions: 0o600
        )
    }

    public static func freebuff(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> CompatibleHookProfile {
        CompatibleHookProfile(
            identifier: .freebuff,
            baseDirectory: homeDirectory.appendingPathComponent(".agents", isDirectory: true),
            fileName: "hooks.json",
            hookSource: "freebuff",
            containerKey: "hooks",
            eventSpecs: [
                CompatibleHookEventSpec(name: "PreToolUse", matcher: "*", timeout: 10),
                CompatibleHookEventSpec(name: "PostToolUse", matcher: "*", timeout: 10),
            ]
        )
    }
}
