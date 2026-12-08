import Foundation

/// Antigravity's `hooks.json` maps hook names to event arrays. The App reads
/// `~/.gemini/config/hooks.json`; the IDE reads
/// `~/.gemini/antigravity-ide/hooks.json`. `PreToolUse` and `PostToolUse`
/// groups carry a matcher and a nested `hooks` array; every other event is a
/// flat list of handlers.
public struct AntigravityHookProfile: Equatable, Sendable {
    public var identifier: AgentIdentifier
    public var baseDirectory: URL
    public var fileName: String
    public var hookSource: String
    public var manifestFileName: String

    public init(
        identifier: AgentIdentifier,
        baseDirectory: URL,
        fileName: String = "hooks.json",
        hookSource: String
    ) {
        self.identifier = identifier
        self.baseDirectory = baseDirectory
        self.fileName = fileName
        self.hookSource = hookSource
        self.manifestFileName = "open-island-\(identifier.rawValue)-hooks-install.json"
    }

    public var configURL: URL { baseDirectory.appendingPathComponent(fileName) }
    public var manifestURL: URL { baseDirectory.appendingPathComponent(manifestFileName) }

    public static func app(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> AntigravityHookProfile {
        AntigravityHookProfile(
            identifier: .antigravity,
            baseDirectory: homeDirectory.appendingPathComponent(".gemini/config", isDirectory: true),
            hookSource: "antigravity"
        )
    }

    public static func ide(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> AntigravityHookProfile {
        AntigravityHookProfile(
            identifier: .antigravityIDE,
            baseDirectory: homeDirectory.appendingPathComponent(".gemini/antigravity-ide", isDirectory: true),
            hookSource: "antigravityide"
        )
    }
}

public struct AntigravityHookFileMutation: Equatable, Sendable {
    public var contents: Data?
    public var changed: Bool
    public var managedHooksPresent: Bool
}

public enum AntigravityHookInstallerError: Error, LocalizedError {
    case invalidJSON
    case invalidHookName

    public var errorDescription: String? {
        switch self {
        case .invalidJSON:
            "The existing Antigravity hooks.json is not a valid JSON object."
        case .invalidHookName:
            "The Antigravity hook name must be a non-empty plain identifier."
        }
    }
}

public enum AntigravityHookInstaller {
    /// Our hook name inside `hooks.json`. Other roots (for example NotchBuddy's
    /// `coucou` key) are preserved untouched.
    public static let hookName = "open-island"

    private enum EventShape {
        case flat
        case grouped
    }

    private struct EventSpec {
        var name: String
        var shape: EventShape
        var timeout: Int
        var matcher: String?
    }

    private static let eventSpecs: [EventSpec] = [
        EventSpec(name: "SessionStart", shape: .flat, timeout: 10),
        EventSpec(name: "PreInvocation", shape: .flat, timeout: 10),
        EventSpec(name: "PostInvocation", shape: .flat, timeout: 10),
        EventSpec(name: "PreToolUse", shape: .grouped, timeout: 30, matcher: "*"),
        EventSpec(name: "PostToolUse", shape: .grouped, timeout: 10, matcher: "*"),
        EventSpec(name: "Stop", shape: .flat, timeout: 10),
    ]

    public static func hookCommand(for binaryPath: String, source: String) -> String {
        "\(shellQuote(binaryPath)) --source \(source)"
    }

    public static func install(
        profile: AntigravityHookProfile,
        existingData: Data?,
        hookCommand: String
    ) throws -> AntigravityHookFileMutation {
        var root = try loadRootObject(from: existingData)
        var group = root[hookName] as? [String: Any] ?? [:]

        for spec in eventSpecs {
            let existing = group[spec.name] as? [Any] ?? []
            switch spec.shape {
            case .flat:
                let cleaned = sanitizeHandlers(existing, profile: profile, managedCommand: hookCommand)
                group[spec.name] = cleaned + [managedHandler(spec: spec, hookCommand: hookCommand)]
            case .grouped:
                let cleaned = sanitizeGroups(existing, profile: profile, managedCommand: hookCommand)
                group[spec.name] = cleaned + [managedGroup(spec: spec, hookCommand: hookCommand)]
            }
        }

        root[hookName] = group
        let data = try serialize(root)

        return AntigravityHookFileMutation(
            contents: data,
            changed: data != existingData,
            managedHooksPresent: true
        )
    }

    public static func uninstall(
        profile: AntigravityHookProfile,
        existingData: Data?,
        managedCommand: String?
    ) throws -> AntigravityHookFileMutation {
        guard let existingData else {
            return AntigravityHookFileMutation(contents: nil, changed: false, managedHooksPresent: false)
        }

        var root = try loadRootObject(from: existingData)
        guard var group = root[hookName] as? [String: Any] else {
            return AntigravityHookFileMutation(contents: existingData, changed: false, managedHooksPresent: false)
        }

        var mutated = false
        for spec in eventSpecs {
            let existing = group[spec.name] as? [Any] ?? []
            switch spec.shape {
            case .flat:
                let cleaned = sanitizeHandlers(existing, profile: profile, managedCommand: managedCommand)
                if cleaned.count != existing.count || containsManagedHandler(existing, profile: profile, managedCommand: managedCommand) {
                    mutated = true
                }
                if cleaned.isEmpty {
                    group.removeValue(forKey: spec.name)
                } else {
                    group[spec.name] = cleaned
                }
            case .grouped:
                let cleaned = sanitizeGroups(existing, profile: profile, managedCommand: managedCommand)
                if cleaned.count != existing.count || containsManagedGroup(existing, profile: profile, managedCommand: managedCommand) {
                    mutated = true
                }
                if cleaned.isEmpty {
                    group.removeValue(forKey: spec.name)
                } else {
                    group[spec.name] = cleaned
                }
            }
        }

        if group.isEmpty {
            root.removeValue(forKey: hookName)
        } else {
            root[hookName] = group
        }

        let contents = root.isEmpty ? nil : try serialize(root)
        return AntigravityHookFileMutation(
            contents: contents,
            changed: mutated || contents != existingData,
            managedHooksPresent: mutated
        )
    }

    public static func containsManagedHooks(
        profile: AntigravityHookProfile,
        existingData: Data?,
        managedCommand: String?
    ) throws -> Bool {
        guard let existingData else {
            return false
        }

        let root = try loadRootObject(from: existingData)
        guard let group = root[hookName] as? [String: Any] else {
            return false
        }

        for spec in eventSpecs {
            let existing = group[spec.name] as? [Any] ?? []
            switch spec.shape {
            case .flat:
                if containsManagedHandler(existing, profile: profile, managedCommand: managedCommand) {
                    return true
                }
            case .grouped:
                if containsManagedGroup(existing, profile: profile, managedCommand: managedCommand) {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Helpers

    private static func loadRootObject(from data: Data?) throws -> [String: Any] {
        guard let data else {
            return [:]
        }

        let object = try JSONSerialization.jsonObject(with: data)
        guard let root = object as? [String: Any] else {
            throw AntigravityHookInstallerError.invalidJSON
        }
        return root
    }

    private static func serialize(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    }

    private static func managedHandler(spec: EventSpec, hookCommand: String) -> [String: Any] {
        [
            "type": "command",
            "command": hookCommand,
            "timeout": spec.timeout,
        ]
    }

    private static func managedGroup(spec: EventSpec, hookCommand: String) -> [String: Any] {
        [
            "matcher": spec.matcher ?? "*",
            "hooks": [managedHandler(spec: spec, hookCommand: hookCommand)],
        ]
    }

    private static func sanitizeHandlers(
        _ handlers: [Any],
        profile: AntigravityHookProfile,
        managedCommand: String?
    ) -> [[String: Any]] {
        handlers.compactMap { item in
            guard let handler = item as? [String: Any] else {
                return nil
            }
            return isManaged(handler, profile: profile, managedCommand: managedCommand) ? nil : handler
        }
    }

    private static func sanitizeGroups(
        _ groups: [Any],
        profile: AntigravityHookProfile,
        managedCommand: String?
    ) -> [[String: Any]] {
        groups.compactMap { item in
            guard var group = item as? [String: Any] else {
                return nil
            }

            let handlers = group["hooks"] as? [Any] ?? []
            let cleaned = sanitizeHandlers(handlers, profile: profile, managedCommand: managedCommand)
            guard !cleaned.isEmpty else {
                return nil
            }
            group["hooks"] = cleaned
            return group
        }
    }

    private static func containsManagedHandler(
        _ handlers: [Any],
        profile: AntigravityHookProfile,
        managedCommand: String?
    ) -> Bool {
        handlers.contains { item in
            guard let handler = item as? [String: Any] else {
                return false
            }
            return isManaged(handler, profile: profile, managedCommand: managedCommand)
        }
    }

    private static func containsManagedGroup(
        _ groups: [Any],
        profile: AntigravityHookProfile,
        managedCommand: String?
    ) -> Bool {
        groups.contains { item in
            guard let group = item as? [String: Any],
                  let handlers = group["hooks"] as? [Any] else {
                return false
            }
            return containsManagedHandler(handlers, profile: profile, managedCommand: managedCommand)
        }
    }

    private static func isManaged(
        _ handler: [String: Any],
        profile: AntigravityHookProfile,
        managedCommand: String?
    ) -> Bool {
        guard let command = handler["command"] as? String else {
            return false
        }

        if let managedCommand, command == managedCommand {
            return true
        }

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

public struct AntigravityHookInstallationStatus: Equatable, Sendable {
    public var profile: AntigravityHookProfile
    public var hooksBinaryURL: URL?
    public var managedHooksPresent: Bool
    public var manifest: AntigravityHookInstallationManifest?

    public init(
        profile: AntigravityHookProfile,
        hooksBinaryURL: URL?,
        managedHooksPresent: Bool,
        manifest: AntigravityHookInstallationManifest?
    ) {
        self.profile = profile
        self.hooksBinaryURL = hooksBinaryURL
        self.managedHooksPresent = managedHooksPresent
        self.manifest = manifest
    }

    public var configURL: URL { profile.configURL }
    public var baseDirectory: URL { profile.baseDirectory }
}

public struct AntigravityHookInstallationManifest: Equatable, Codable, Sendable {
    public var hookCommand: String
    public var installedAt: Date

    public init(hookCommand: String, installedAt: Date = .now) {
        self.hookCommand = hookCommand
        self.installedAt = installedAt
    }
}

public final class AntigravityHookInstallationManager: @unchecked Sendable {
    public let profile: AntigravityHookProfile
    public let managedHooksBinaryURL: URL
    private let fileManager: FileManager

    public init(
        profile: AntigravityHookProfile,
        managedHooksBinaryURL: URL = ManagedHooksBinary.defaultURL(),
        fileManager: FileManager = .default
    ) {
        self.profile = profile
        self.managedHooksBinaryURL = managedHooksBinaryURL.standardizedFileURL
        self.fileManager = fileManager
    }

    public func status(hooksBinaryURL: URL? = nil) throws -> AntigravityHookInstallationStatus {
        let existingData = try? Data(contentsOf: profile.configURL)
        let manifest = try loadManifest()
        let resolvedBinaryURL = resolvedHooksBinaryURL(explicitURL: hooksBinaryURL)
        let managedCommand = manifest?.hookCommand
            ?? resolvedBinaryURL.map { AntigravityHookInstaller.hookCommand(for: $0.path, source: profile.hookSource) }
        let present = try AntigravityHookInstaller.containsManagedHooks(
            profile: profile,
            existingData: existingData,
            managedCommand: managedCommand
        )

        return AntigravityHookInstallationStatus(
            profile: profile,
            hooksBinaryURL: resolvedBinaryURL,
            managedHooksPresent: present,
            manifest: manifest
        )
    }

    @discardableResult
    public func install(hooksBinaryURL: URL) throws -> AntigravityHookInstallationStatus {
        try fileManager.createDirectory(at: profile.baseDirectory, withIntermediateDirectories: true)

        let existingData = try? Data(contentsOf: profile.configURL)
        let installedBinaryURL = try ManagedHooksBinary.install(
            from: hooksBinaryURL,
            to: managedHooksBinaryURL,
            fileManager: fileManager
        )
        let command = AntigravityHookInstaller.hookCommand(
            for: installedBinaryURL.path,
            source: profile.hookSource
        )
        let mutation = try AntigravityHookInstaller.install(
            profile: profile,
            existingData: existingData,
            hookCommand: command
        )

        if mutation.changed, fileManager.fileExists(atPath: profile.configURL.path) {
            try backupFile(at: profile.configURL)
        }

        if let contents = mutation.contents {
            try contents.write(to: profile.configURL, options: .atomic)
        }

        let manifest = AntigravityHookInstallationManifest(hookCommand: command)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: profile.manifestURL, options: .atomic)

        return try status(hooksBinaryURL: installedBinaryURL)
    }

    @discardableResult
    public func uninstall() throws -> AntigravityHookInstallationStatus {
        let manifest = try loadManifest()
        let existingData = try? Data(contentsOf: profile.configURL)
        let mutation = try AntigravityHookInstaller.uninstall(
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

    private func loadManifest() throws -> AntigravityHookInstallationManifest? {
        guard fileManager.fileExists(atPath: profile.manifestURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: profile.manifestURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AntigravityHookInstallationManifest.self, from: data)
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
