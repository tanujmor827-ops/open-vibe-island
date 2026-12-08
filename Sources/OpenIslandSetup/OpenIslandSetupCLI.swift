import Foundation
import OpenIslandCore

@main
struct OpenIslandSetupCLI {
    static func main() {
        do {
            let command = try SetupCommand(arguments: Array(CommandLine.arguments.dropFirst()))
            try command.run()
        } catch let error as SetupError {
            fputs("error: \(error.localizedDescription)\n", stderr)
            exit(1)
        } catch {
            fputs("error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}

private struct SetupCommand {
    enum Action: String {
        case install
        case uninstall
        case status
        case installClaude
        case uninstallClaude
        case statusClaude
        case installKimi
        case uninstallKimi
        case statusKimi
        case installGrok
        case uninstallGrok
        case statusGrok
        case installZcode
        case uninstallZcode
        case statusZcode
        case installHermes
        case uninstallHermes
        case statusHermes
        case installT3Code
        case uninstallT3Code
        case statusT3Code
        case installAntigravity
        case uninstallAntigravity
        case statusAntigravity
        case installAntigravityIDE
        case uninstallAntigravityIDE
        case statusAntigravityIDE
        case installMinimax
        case uninstallMinimax
        case statusMinimax
        case installDevin
        case uninstallDevin
        case statusDevin
        case installFreebuff
        case uninstallFreebuff
        case statusFreebuff
    }

    let action: Action
    let codexDirectory: URL
    let claudeDirectory: URL
    let kimiDirectory: URL
    let grokDirectory: URL
    let zcodeDirectory: URL
    let hermesDirectory: URL
    let devinDirectory: URL
    let minimaxDirectory: URL
    let freebuffDirectory: URL
    let antigravityDirectory: URL
    let antigravityIDEDirectory: URL
    let hooksBinary: URL?

    init(arguments: [String]) throws {
        guard let rawAction = arguments.first,
              let action = Action(rawValue: rawAction) else {
            throw SetupError.usage
        }

        self.action = action

        var hooksBinary: URL?
        var codexDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        var claudeDirectory = ClaudeConfigDirectory.resolved()
        var kimiDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".kimi", isDirectory: true)
        var grokDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grok", isDirectory: true)
        var zcodeDirectory = ZCodeHookInstallationManager.defaultDirectory
        var hermesDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".hermes", isDirectory: true)
        var devinDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/devin", isDirectory: true)
        var minimaxDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".minimax", isDirectory: true)
        var freebuffDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".agents", isDirectory: true)
        var antigravityDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/config", isDirectory: true)
        var antigravityIDEDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/antigravity-ide", isDirectory: true)

        var index = 1
        while index < arguments.count {
            switch arguments[index] {
            case "--hooks-binary":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--hooks-binary")
                }
                hooksBinary = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--codex-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--codex-dir")
                }
                codexDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--claude-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--claude-dir")
                }
                claudeDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--kimi-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--kimi-dir")
                }
                kimiDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--grok-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--grok-dir")
                }
                grokDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--zcode-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--zcode-dir")
                }
                zcodeDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--hermes-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--hermes-dir")
                }
                hermesDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--devin-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--devin-dir")
                }
                devinDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--minimax-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--minimax-dir")
                }
                minimaxDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--freebuff-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--freebuff-dir")
                }
                freebuffDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--antigravity-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--antigravity-dir")
                }
                antigravityDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            case "--antigravity-ide-dir":
                index += 1
                guard index < arguments.count else {
                    throw SetupError.missingValue("--antigravity-ide-dir")
                }
                antigravityIDEDirectory = URL(fileURLWithPath: arguments[index]).standardizedFileURL

            default:
                throw SetupError.unexpectedArgument(arguments[index])
            }

            index += 1
        }

        if (action == .install || action == .installClaude || action == .installKimi || action == .installGrok || action == .installZcode || action == .installHermes || action == .installT3Code || action == .installAntigravity || action == .installAntigravityIDE || action == .installMinimax || action == .installDevin || action == .installFreebuff), hooksBinary == nil {
            hooksBinary = HooksBinaryLocator.locate()
        }

        self.codexDirectory = codexDirectory
        self.claudeDirectory = claudeDirectory
        self.kimiDirectory = kimiDirectory
        self.grokDirectory = grokDirectory
        self.zcodeDirectory = zcodeDirectory
        self.hermesDirectory = hermesDirectory
        self.devinDirectory = devinDirectory
        self.minimaxDirectory = minimaxDirectory
        self.freebuffDirectory = freebuffDirectory
        self.antigravityDirectory = antigravityDirectory
        self.antigravityIDEDirectory = antigravityIDEDirectory
        self.hooksBinary = hooksBinary
    }

    func run() throws {
        switch action {
        case .install:
            try install()
        case .uninstall:
            try uninstall()
        case .status:
            try status()
        case .installClaude:
            try installClaude()
        case .uninstallClaude:
            try uninstallClaude()
        case .statusClaude:
            try statusClaude()
        case .installKimi:
            try installKimi()
        case .uninstallKimi:
            try uninstallKimi()
        case .statusKimi:
            try statusKimi()
        case .installGrok:
            try installGrok()
        case .uninstallGrok:
            try uninstallGrok()
        case .statusGrok:
            try statusGrok()
        case .installZcode:
            try installZcode()
        case .uninstallZcode:
            try uninstallZcode()
        case .statusZcode:
            try statusZcode()
        case .installHermes:
            try installHermes()
        case .uninstallHermes:
            try uninstallHermes()
        case .statusHermes:
            try statusHermes()
        case .installT3Code:
            try installT3Code()
        case .uninstallT3Code:
            try uninstallT3Code()
        case .statusT3Code:
            try statusT3Code()
        case .installAntigravity:
            try installAntigravity()
        case .uninstallAntigravity:
            try uninstallAntigravity()
        case .statusAntigravity:
            try statusAntigravity()
        case .installAntigravityIDE:
            try installAntigravityIDE()
        case .uninstallAntigravityIDE:
            try uninstallAntigravityIDE()
        case .statusAntigravityIDE:
            try statusAntigravityIDE()
        case .installMinimax:
            try installMinimax()
        case .uninstallMinimax:
            try uninstallMinimax()
        case .statusMinimax:
            try statusMinimax()
        case .installDevin:
            try installDevin()
        case .uninstallDevin:
            try uninstallDevin()
        case .statusDevin:
            try statusDevin()
        case .installFreebuff:
            try installFreebuff()
        case .uninstallFreebuff:
            try uninstallFreebuff()
        case .statusFreebuff:
            try statusFreebuff()
        }
    }

    private func install() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = CodexHookInstallationManager(codexDirectory: codexDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island Codex hooks.")
        print("Codex dir: \(status.codexDirectory.path)")
        print("Hooks binary: \(hooksBinary.path)")
        if status.manifest?.enabledCodexHooksFeature == true {
            print("Updated config.toml to enable Codex hooks")
        } else {
            print("config.toml already had Codex hooks enabled")
        }
    }

    private func uninstall() throws {
        let manager = CodexHookInstallationManager(codexDirectory: codexDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island Codex hooks.")
        print("Codex dir: \(status.codexDirectory.path)")
        if FileManager.default.fileExists(atPath: status.hooksURL.path) {
            print("Preserved unrelated hooks.json entries.")
        }
    }

    private func status() throws {
        let manager = CodexHookInstallationManager(codexDirectory: codexDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Codex dir: \(status.codexDirectory.path)")
        print("Feature flag enabled: \(status.featureFlagEnabled ? "yes" : "no")")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let hooksBinary {
            print("Hooks binary: \(hooksBinary.path)")
        }
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Feature enabled by installer: \(manifest.enabledCodexHooksFeature ? "yes" : "no")")
        } else {
            print("Manifest: missing")
        }
    }

    private func installClaude() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = ClaudeHookInstallationManager(claudeDirectory: claudeDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island Claude hooks.")
        print("Claude dir: \(status.claudeDirectory.path)")
        print("Hooks binary: \(hooksBinary.path)")
        if status.hasClaudeIslandHooks {
            print("Note: claude-island hooks are still present alongside Open Island hooks.")
        }
    }

    private func uninstallClaude() throws {
        let manager = ClaudeHookInstallationManager(claudeDirectory: claudeDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island Claude hooks.")
        print("Claude dir: \(status.claudeDirectory.path)")
        if status.hasClaudeIslandHooks {
            print("Preserved claude-island hooks.")
        }
    }

    private func statusClaude() throws {
        let manager = ClaudeHookInstallationManager(claudeDirectory: claudeDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Claude dir: \(status.claudeDirectory.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        print("claude-island hooks present: \(status.hasClaudeIslandHooks ? "yes" : "no")")
        if let hooksBinary {
            print("Hooks binary: \(hooksBinary.path)")
        }
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    private func installKimi() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = KimiHookInstallationManager(kimiDirectory: kimiDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island Kimi hooks.")
        print("Kimi dir: \(status.kimiDirectory.path)")
        print("Hooks binary: \(hooksBinary.path)")
    }

    private func uninstallKimi() throws {
        let manager = KimiHookInstallationManager(kimiDirectory: kimiDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island Kimi hooks.")
        print("Kimi dir: \(status.kimiDirectory.path)")
        if FileManager.default.fileExists(atPath: status.configURL.path) {
            print("Preserved unrelated [[hooks]] entries in config.toml.")
        }
    }

    private func statusKimi() throws {
        let manager = KimiHookInstallationManager(kimiDirectory: kimiDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Kimi dir: \(status.kimiDirectory.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let hooksBinary {
            print("Hooks binary: \(hooksBinary.path)")
        }
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    private func installGrok() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = GrokHookInstallationManager(grokDirectory: grokDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island Grok hooks.")
        print("Grok dir: \(status.grokDirectory.path)")
        print("Hooks file: \(status.hooksURL.path)")
        print("Hooks binary: \(hooksBinary.path)")
    }

    private func uninstallGrok() throws {
        let manager = GrokHookInstallationManager(grokDirectory: grokDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island Grok hooks.")
        print("Grok dir: \(status.grokDirectory.path)")
        if FileManager.default.fileExists(atPath: status.hooksURL.path) {
            print("Note: hooks file still present.")
        }
    }

    private func statusGrok() throws {
        let manager = GrokHookInstallationManager(grokDirectory: grokDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Grok dir: \(status.grokDirectory.path)")
        print("Hooks file: \(status.hooksURL.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let hooksBinary {
            print("Hooks binary: \(hooksBinary.path)")
        }
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    private func installZcode() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = ZCodeHookInstallationManager(zcodeDirectory: zcodeDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island ZCode hooks.")
        print("ZCode dir: \(status.zcodeDirectory.path)")
        print("Config file: \(status.configURL.path)")
        if let resolvedBinaryURL = status.hooksBinaryURL {
            print("Hooks binary: \(resolvedBinaryURL.path)")
        }
    }

    private func uninstallZcode() throws {
        let manager = ZCodeHookInstallationManager(zcodeDirectory: zcodeDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island ZCode hooks.")
        print("ZCode dir: \(status.zcodeDirectory.path)")
        if FileManager.default.fileExists(atPath: status.configURL.path) {
            print("Preserved unrelated hooks entries in config.json.")
        }
    }

    private func statusZcode() throws {
        let manager = ZCodeHookInstallationManager(zcodeDirectory: zcodeDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("ZCode dir: \(status.zcodeDirectory.path)")
        print("Config file: \(status.configURL.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let resolvedBinaryURL = status.hooksBinaryURL {
            print("Hooks binary: \(resolvedBinaryURL.path)")
        }
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    private func installHermes() throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = HermesHookInstallationManager(hermesDirectory: hermesDirectory)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island Hermes hooks.")
        print("Hermes dir: \(status.hermesDirectory.path)")
        print("Config: \(status.configURL.path)")
        print("Hooks binary: \(hooksBinary.path)")
    }

    private func uninstallHermes() throws {
        let manager = HermesHookInstallationManager(hermesDirectory: hermesDirectory)
        let status = try manager.uninstall()

        print("Removed Open Island Hermes hooks.")
        print("Hermes dir: \(status.hermesDirectory.path)")
        print("Config: \(status.configURL.path)")
        if status.managedHooksPresent {
            print("Note: managed hooks still present.")
        }
    }

    private func statusHermes() throws {
        let manager = HermesHookInstallationManager(hermesDirectory: hermesDirectory)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Hermes dir: \(status.hermesDirectory.path)")
        print("Config: \(status.configURL.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    // MARK: - T3 Code

    private func installT3Code() throws {
        print("T3 Code has no user-level hook file: it drives the underlying agent CLIs with their own configs.")
        print("Open Island tags T3 runs as \"t3-code\" when T3CODE_HOME, T3CODE_CLI_PATH, or T3CODE_DESKTOP_HOST_SCOPE is set.")
        print("Install the Claude Code hooks (installClaude) so T3's Claude runs reach Open Island.")
    }

    private func uninstallT3Code() throws {
        print("T3 Code has no Open Island hook file to remove.")
    }

    private func statusT3Code() throws {
        print("T3 Code: env-based tagging (no hook file).")
        print("Managed hooks present: no")
    }

    // MARK: - Antigravity

    private var antigravityProfile: AntigravityHookProfile {
        AntigravityHookProfile(
            identifier: .antigravity,
            baseDirectory: antigravityDirectory,
            hookSource: "antigravity"
        )
    }

    private var antigravityIDEProfile: AntigravityHookProfile {
        AntigravityHookProfile(
            identifier: .antigravityIDE,
            baseDirectory: antigravityIDEDirectory,
            hookSource: "antigravityide"
        )
    }

    private func installAntigravity() throws {
        try installAntigravity(profile: antigravityProfile)
    }

    private func uninstallAntigravity() throws {
        try uninstallAntigravity(profile: antigravityProfile)
    }

    private func statusAntigravity() throws {
        try statusAntigravity(profile: antigravityProfile)
    }

    private func installAntigravityIDE() throws {
        try installAntigravity(profile: antigravityIDEProfile)
    }

    private func uninstallAntigravityIDE() throws {
        try uninstallAntigravity(profile: antigravityIDEProfile)
    }

    private func statusAntigravityIDE() throws {
        try statusAntigravity(profile: antigravityIDEProfile)
    }

    private func installAntigravity(profile: AntigravityHookProfile) throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = AntigravityHookInstallationManager(profile: profile)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island \(status.profile.identifier == .antigravity ? "Antigravity" : "Antigravity IDE") hooks.")
        print("Config: \(status.configURL.path)")
        print("Hooks binary: \(hooksBinary.path)")
    }

    private func uninstallAntigravity(profile: AntigravityHookProfile) throws {
        let manager = AntigravityHookInstallationManager(profile: profile)
        let status = try manager.uninstall()

        print("Removed Open Island \(status.profile.identifier == .antigravity ? "Antigravity" : "Antigravity IDE") hooks.")
        print("Config: \(status.configURL.path)")
    }

    private func statusAntigravity(profile: AntigravityHookProfile) throws {
        let manager = AntigravityHookInstallationManager(profile: profile)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Config: \(status.configURL.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }

    // MARK: - Compatible JSON hooks (MiniMax, Devin, Freebuff)

    private var minimaxProfile: CompatibleHookProfile {
        var profile = CompatibleHookProfiles.minimax()
        profile.baseDirectory = minimaxDirectory
        return profile
    }

    private var devinProfile: CompatibleHookProfile {
        var profile = CompatibleHookProfiles.devin()
        profile.baseDirectory = devinDirectory
        return profile
    }

    private var freebuffProfile: CompatibleHookProfile {
        var profile = CompatibleHookProfiles.freebuff()
        profile.baseDirectory = freebuffDirectory
        return profile
    }

    private func installMinimax() throws {
        try installCompatible(profile: minimaxProfile, label: "MiniMax Code")
    }

    private func uninstallMinimax() throws {
        try uninstallCompatible(profile: minimaxProfile, label: "MiniMax Code")
    }

    private func statusMinimax() throws {
        try statusCompatible(profile: minimaxProfile)
    }

    private func installDevin() throws {
        try installCompatible(profile: devinProfile, label: "Devin")
    }

    private func uninstallDevin() throws {
        try uninstallCompatible(profile: devinProfile, label: "Devin")
    }

    private func statusDevin() throws {
        try statusCompatible(profile: devinProfile)
    }

    private func installFreebuff() throws {
        try installCompatible(profile: freebuffProfile, label: "Freebuff")
    }

    private func uninstallFreebuff() throws {
        try uninstallCompatible(profile: freebuffProfile, label: "Freebuff")
    }

    private func statusFreebuff() throws {
        try statusCompatible(profile: freebuffProfile)
    }

    private func installCompatible(profile: CompatibleHookProfile, label: String) throws {
        guard let hooksBinary else {
            throw SetupError.usage
        }

        let manager = CompatibleHookInstallationManager(profile: profile)
        let status = try manager.install(hooksBinaryURL: hooksBinary)

        print("Installed Open Island \(label) hooks.")
        print("Config: \(status.configURL.path)")
        print("Hooks binary: \(hooksBinary.path)")
        if profile.identifier == .freebuff {
            print("Note: Freebuff asks you to approve each hook in Settings > Hooks before it runs.")
        }
    }

    private func uninstallCompatible(profile: CompatibleHookProfile, label: String) throws {
        let manager = CompatibleHookInstallationManager(profile: profile)
        let status = try manager.uninstall()

        print("Removed Open Island \(label) hooks.")
        print("Config: \(status.configURL.path)")
    }

    private func statusCompatible(profile: CompatibleHookProfile) throws {
        let manager = CompatibleHookInstallationManager(profile: profile)
        let status = try manager.status(hooksBinaryURL: hooksBinary)

        print("Config: \(status.configURL.path)")
        print("Managed hooks present: \(status.managedHooksPresent ? "yes" : "no")")
        if let manifest = status.manifest {
            print("Manifest: present")
            print("Hook command: \(manifest.hookCommand)")
        } else {
            print("Manifest: missing")
        }
    }
}

private enum SetupError: Error, LocalizedError {
    case usage
    case missingValue(String)
    case unexpectedArgument(String)

    var errorDescription: String? {
        switch self {
        case .usage:
            """
            Usage:
              swift run OpenIslandSetup install [--hooks-binary /abs/path/to/OpenIslandHooks] [--codex-dir /abs/path/to/.codex]
              swift run OpenIslandSetup uninstall [--codex-dir /abs/path/to/.codex]
              swift run OpenIslandSetup status [--hooks-binary /abs/path/to/OpenIslandHooks] [--codex-dir /abs/path/to/.codex]
              swift run OpenIslandSetup installClaude [--hooks-binary /abs/path/to/OpenIslandHooks] [--claude-dir /abs/path/to/.claude]
              swift run OpenIslandSetup uninstallClaude [--claude-dir /abs/path/to/.claude]
              swift run OpenIslandSetup statusClaude [--hooks-binary /abs/path/to/OpenIslandHooks] [--claude-dir /abs/path/to/.claude]
              swift run OpenIslandSetup installKimi [--hooks-binary /abs/path/to/OpenIslandHooks] [--kimi-dir /abs/path/to/.kimi]
              swift run OpenIslandSetup uninstallKimi [--kimi-dir /abs/path/to/.kimi]
              swift run OpenIslandSetup statusKimi [--hooks-binary /abs/path/to/OpenIslandHooks] [--kimi-dir /abs/path/to/.kimi]
              swift run OpenIslandSetup installGrok [--hooks-binary /abs/path/to/OpenIslandHooks] [--grok-dir /abs/path/to/.grok]
              swift run OpenIslandSetup uninstallGrok [--grok-dir /abs/path/to/.grok]
              swift run OpenIslandSetup statusGrok [--hooks-binary /abs/path/to/OpenIslandHooks] [--grok-dir /abs/path/to/.grok]
              swift run OpenIslandSetup installZcode [--hooks-binary /abs/path/to/OpenIslandHooks] [--zcode-dir /abs/path/to/.zcode/cli]
              swift run OpenIslandSetup uninstallZcode [--zcode-dir /abs/path/to/.zcode/cli]
              swift run OpenIslandSetup statusZcode [--hooks-binary /abs/path/to/OpenIslandHooks] [--zcode-dir /abs/path/to/.zcode/cli]
              swift run OpenIslandSetup installHermes [--hooks-binary /abs/path/to/OpenIslandHooks] [--hermes-dir /abs/path/to/.hermes]
              swift run OpenIslandSetup uninstallHermes [--hermes-dir /abs/path/to/.hermes]
              swift run OpenIslandSetup statusHermes [--hooks-binary /abs/path/to/OpenIslandHooks] [--hermes-dir /abs/path/to/.hermes]
              swift run OpenIslandSetup installDevin [--hooks-binary /abs/path/to/OpenIslandHooks] [--devin-dir /abs/path/to/.config/devin]
              swift run OpenIslandSetup uninstallDevin [--devin-dir /abs/path/to/.config/devin]
              swift run OpenIslandSetup statusDevin [--hooks-binary /abs/path/to/OpenIslandHooks] [--devin-dir /abs/path/to/.config/devin]
              swift run OpenIslandSetup installMinimax [--hooks-binary /abs/path/to/OpenIslandHooks] [--minimax-dir /abs/path/to/.minimax]
              swift run OpenIslandSetup uninstallMinimax [--minimax-dir /abs/path/to/.minimax]
              swift run OpenIslandSetup statusMinimax [--hooks-binary /abs/path/to/OpenIslandHooks] [--minimax-dir /abs/path/to/.minimax]
              swift run OpenIslandSetup installFreebuff [--hooks-binary /abs/path/to/OpenIslandHooks] [--freebuff-dir /abs/path/to/.agents]
              swift run OpenIslandSetup uninstallFreebuff [--freebuff-dir /abs/path/to/.agents]
              swift run OpenIslandSetup statusFreebuff [--hooks-binary /abs/path/to/OpenIslandHooks] [--freebuff-dir /abs/path/to/.agents]
              swift run OpenIslandSetup installAntigravity [--hooks-binary /abs/path/to/OpenIslandHooks] [--antigravity-dir /abs/path/to/.gemini/config]
              swift run OpenIslandSetup uninstallAntigravity [--antigravity-dir /abs/path/to/.gemini/config]
              swift run OpenIslandSetup statusAntigravity [--hooks-binary /abs/path/to/OpenIslandHooks] [--antigravity-dir /abs/path/to/.gemini/config]
              swift run OpenIslandSetup installAntigravityIDE [--hooks-binary /abs/path/to/OpenIslandHooks] [--antigravity-ide-dir /abs/path/to/.gemini/antigravity-ide]
              swift run OpenIslandSetup uninstallAntigravityIDE [--antigravity-ide-dir /abs/path/to/.gemini/antigravity-ide]
              swift run OpenIslandSetup statusAntigravityIDE [--hooks-binary /abs/path/to/OpenIslandHooks] [--antigravity-ide-dir /abs/path/to/.gemini/antigravity-ide]
              swift run OpenIslandSetup installT3Code
              swift run OpenIslandSetup uninstallT3Code
              swift run OpenIslandSetup statusT3Code
            """
        case let .missingValue(flag):
            "Missing value for \(flag)"
        case let .unexpectedArgument(argument):
            "Unexpected argument: \(argument)"
        }
    }
}
