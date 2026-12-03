// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import AppKit

/// Antigravity's limits as its CLI, `agy`, reports them.
///
/// `agy -p "/usage" --output-format json` answers the read-only `/usage`
/// command without starting an agent turn when slash commands are enabled.
/// The version and settings checks below prevent known prompt fallback. Its `command.data` carries groups and buckets with
/// stable ids, windows, remaining fractions and reset times.
/// Measured on 2026-10-14 with `agy` 1.3.5; see
/// [Docs/providers/antigravity.md](../../Docs/providers/antigravity.md).
///
/// It uses the login the CLI saved. Pulse starts the program and reads its
/// standard output; it never reads the CLI's credentials.
extension AntigravityUsageService {
    /// What the CLI said, before it is weighed against the language server.
    enum CLIAnswer: Equatable {
        /// Limits, already inverted into what is gone.
        case windows([UsageWindow])
        /// A successful answer with no limits in it.
        case noLimits
        /// It ran and did not answer. The reason is for the diagnostics.
        case failed(ProviderUsage.Unavailability)
        /// It was not asked: it would not start (`.antigravityCLIMissing`), or
        /// is too old to be asked safely (`.antigravityCLIOutdated`, see
        /// `cliMinimumVersion`).
        case notAsked(ProviderUsage.Unavailability)
    }

    /// The first `agy` that answers `-p "/usage"` itself.
    ///
    /// **Older versions must not be asked.** Before 1.1.11 a slash command in
    /// print mode fell through as literal prompt text, so `-p "/usage"` was
    /// *sent to the model*: it would spend the quota it is meant to measure and
    /// leave a conversation behind, on every refresh. Pulse sends nothing on
    /// the user's behalf, so a version that cannot be read counts as too old.
    static let cliMinimumVersion = [1, 1, 11]

    static let cliArguments = ["-p", "/usage", "--output-format", "json"]

    /// A run took 8.5 seconds when measured, most of it the CLI's own
    /// eligibility check over the network.
    private static let cliDeadline: TimeInterval = 30
    private static let versionDeadline: TimeInterval = 10
    private static let cliOutputCeiling = 512 * 1024

    /// The installer puts `agy` in `~/.local/bin`; Homebrew's cask links it
    /// into its own `bin`. Only `agy` is looked for: `antigravity` is also the
    /// name of the editor's own shell command, which is a different program.
    ///
    /// **Then the copies Gemini.app keeps.** The Gemini desktop app carries
    /// Antigravity and runs no language server of its own, so someone who has
    /// only Gemini.app has only its CLI (#106). Last, so a CLI installed on
    /// purpose is the one asked.
    static func locateCLI(home: String = NSHomeDirectory(),
                          geminiApp: URL? = installedGeminiApp(),
                          isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> URL? {
        CommandLocator.locate("agy") ?? geminiAppCLI(home: home, app: geminiApp, isExecutable: isExecutable)
    }

    /// `~/.gemini/bin/agy` first: Gemini.app's updater puts it there and
    /// keeps it current (`agy.version.json` beside it). It appears only once
    /// that updater has run, so not every Mac with Gemini.app has it (#129).
    /// The copy inside the app, `Contents/Helpers/agy`, is always there but
    /// is as old as the app: measured on 2026-11-27, Gemini.app 1.147 carried
    /// agy 1.5.5 while `~/.gemini/bin` held 1.5.10, and both answered
    /// `/usage`. `app` is where Launch Services says Gemini.app is, or nil.
    static func geminiAppCLI(home: String, app: URL?, isExecutable: (String) -> Bool) -> URL? {
        let bundle = app ?? URL(fileURLWithPath: "/Applications/Gemini.app")
        return ["\(home)/.gemini/bin/agy", bundle.appendingPathComponent("Contents/Helpers/agy").path]
            .first(where: isExecutable)
            .map { URL(fileURLWithPath: $0) }
    }

    /// Wherever Gemini.app is — `~/Applications`, a second drive — Launch
    /// Services knows it by its bundle id (checked on Gemini.app 1.147).
    static func installedGeminiApp() -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.GeminiMacOS")
    }

    /// Use the documented, unmodified CLI; do not intercept its own sign-in behavior.
    static func cliEnvironment(binary: URL, inherited: [String: String] = BoundedProcess.inheritedEnvironment)
        -> [String: String] {
        BoundedProcess.environment(leading: binary, over: inherited)
    }

    /// - Parameter offline: whether macOS reports no route out at all.
    static func askCLI(_ binary: URL, offline: Bool = NetworkPath.isOffline) async -> CLIAnswer {
        // **Not without a network** (#134). `agy` takes a token renewal that
        // could not reach Google for a missing login and starts signing in
        // again. The reading comes back when the route does.
        guard !offline else { return .failed(.unreachable) }
        return await AntigravitySession.shared.probe { await askCLINow(binary) }
    }

    /// One probe, with no opinion about whether it should have been started.
    /// `askCLI` is the gate in front of this.
    static func askCLINow(
        _ binary: URL, inherited: [String: String] = BoundedProcess.inheritedEnvironment
    ) async -> CLIAnswer {
        let environment = cliEnvironment(binary: binary, inherited: inherited)

        switch await BoundedProcess.run(
            binary, ["--version"],
            environment: environment,
            deadline: versionDeadline,
            outputCeiling: 4 * 1024
        ) {
        case .success(let printed) where answersUsageItself(version: String(decoding: printed, as: UTF8.self)):
            break
        case .failure(.couldNotStart):
            return .notAsked(.antigravityCLIMissing)
        default:
            return .notAsked(.antigravityCLIOutdated)
        }

        // Check immediately before passing /usage to print mode. A disabled
        // or unreadable config must not turn a refresh into a model request.
        guard cliSlashCommandsAreEnabled(home: environment["HOME"] ?? NSHomeDirectory()) else {
            return .notAsked(.antigravityCLISettingsBlocked)
        }
        switch await BoundedProcess.run(
            binary, cliArguments,
            environment: environment,
            // An empty folder rather than wherever Pulse was started: the CLI
            // looks for project files around the folder it runs in.
            currentDirectory: FileManager.default.temporaryDirectory,
            deadline: cliDeadline,
            outputCeiling: cliOutputCeiling
        ) {
        case .success(let data):
            let text = String(decoding: data, as: UTF8.self)
            if AntigravityLoginTranscript.unsupportedRegion(text) || AntigravityLoginTranscript.asksToSignIn(text) {
                return cliFailure(text: text)
            }
            return cliAnswer(from: data)
        case .failure(.couldNotStart): return .notAsked(.antigravityCLIMissing)
        case .failure(.timedOut(let error, let output)):
            // A sign-in that opened a page and then waited out the deadline
            // still printed why. A slow eligibility check did not, and stays
            // a timeout.
            let failure = cliFailure(text: combined(error, output))
            if case .failed(.unreadableReply) = failure { return .failed(.unreachable) }
            return failure
        // A failed run exits 1 with `status: "ERROR"` and a message, which
        // does not say reliably whether the cause is the network or the login
        // — except when the message is the sign-in prompt itself.
        case .failure(.exited(_, let error, let output)):
            return cliFailure(text: combined(error, output))
        }
    }

    /// Google documents this CLI settings file and the default value (false).
    /// Read only the supported preference, without reading credentials,
    /// logging settings, overriding the user's choice or editing the file.
    static func cliSlashCommandsAreEnabled(home: String) -> Bool {
        guard home.hasPrefix("/") else { return false }
        let path = URL(fileURLWithPath: home, isDirectory: true)
            .appendingPathComponent(".gemini/antigravity-cli/settings.json")
        let ceiling = 1024 * 1024
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: path.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { return false }
            let file = try FileHandle(forReadingFrom: path)
            defer { try? file.close() }
            guard let data = try file.read(upToCount: ceiling + 1), data.count <= ceiling else {
                return false
            }
            return !(try JSONDecoder().decode(CLISlashCommandSettings.self, from: data)).disabled
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return true
        } catch {
            return false
        }
    }

    private struct CLISlashCommandSettings: Decodable {
        let disabled: Bool
        private enum CodingKeys: String, CodingKey { case disableSlashCommands }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            disabled = try values.contains(.disableSlashCommands)
                ? values.decode(Bool.self, forKey: .disableSlashCommands)
                : false
        }
    }

    /// What a probe that did not produce usage figures actually said.
    static func cliFailure(text: String) -> CLIAnswer {
        if AntigravityLoginTranscript.unsupportedRegion(text) {
            return .failed(.antigravityUnsupportedRegion)
        }
        if AntigravityLoginTranscript.asksToSignIn(text) {
            return .failed(.antigravitySignInRequired)
        }
        return .failed(.unreadableReply)
    }

    private static func combined(_ error: String, _ output: Data) -> String {
        error + "\n" + (String(data: output, encoding: .utf8) ?? "")
    }

    /// Whether `agy --version` names a version at or past `cliMinimumVersion`.
    static func answersUsageItself(version printed: String) -> Bool {
        let text = printed.trimmingCharacters(in: .whitespacesAndNewlines)
        // "1.3.5", possibly with a suffix such as "-beta" on the last part.
        let parts = text.split(separator: ".").map { part in Int(part.prefix { $0.isNumber }) }
        guard parts.count >= 2, !parts.contains(nil) else { return false }

        let numbers = parts.compactMap { $0 }
        for (index, minimum) in cliMinimumVersion.enumerated() {
            let value = index < numbers.count ? numbers[index] : 0
            if value != minimum { return value > minimum }
        }
        return true
    }

    /// Internal so a test can hold a captured reply against it; do not tidy it
    /// back to `private`.
    static func cliAnswer(from data: Data) -> CLIAnswer {
        guard
            let reply = try? JSONDecoder().decode(CLIReply.self, from: data),
            reply.status == "SUCCESS",
            let usage = reply.command?.data
        else { return .failed(.unreadableReply) }

        let windows = windows(from: usage.asQuotaReply)
        return windows.isEmpty ? .noLimits : .windows(windows)
    }

    /// The CLI's answer next to the language server's.
    ///
    /// **When the CLI does not answer, the language server's reason stands.**
    /// The CLI is a fallback, and it fails in ways that do not say why: a run
    /// that exits with an error may be a network fault or a CLI that was never
    /// signed in. Reporting that as a failure would raise a notification for
    /// someone who installed `agy`, never used it, and closed the editor. The
    /// CLI's attempt is still recorded, so the diagnostics show it.
    static func weigh(server: ProviderUsage, cli: CLIAnswer, now: Date = Date()) -> ProviderUsage {
        switch cli {
        case .windows(let windows):
            return ProviderUsage(
                account: AccountKey(.antigravity),
                windows: windows,
                observedAt: now,
                state: .live,
                // `/usage` does not name the plan, and nothing else the CLI
                // answers in print mode does either.
                plan: nil,
                // `/credits` reports a separate AI-credit balance, not the
                // plan's quota. Not read; see the provider's page.
                creditBalance: nil
            )
            .recording(.antigravityCLI, after: server.attempts)

        case .noLimits:
            // The account answered and has no limits on it. That is a better
            // account than "open Antigravity", whatever the server said.
            return ProviderUsage.unavailable(.antigravity, reason: .noLimitsReported)
                .recording(.antigravityCLI, after: server.attempts)

        case .failed(let reason):
            // The editor is not open, and the CLI asked for a sign-in or
            // refused the region. "Open Antigravity" would launch the app,
            // which is another way to open the same page. Say which it was.
            if server.state == .unavailable(.antigravityNotRunning),
               reason == .antigravitySignInRequired || reason == .antigravityUnsupportedRegion {
                return ProviderUsage.unavailable(.antigravity, reason: reason)
                    .recording(.antigravityCLI, after: server.attempts)
            }
            var result = server
            result.attempts.append(.init(route: .antigravityCLI, state: .unavailable(reason)))
            return result

        case .notAsked:
            return server
        }
    }

    /// The CLI's answer when it is the only route asked (Settings → *Read
    /// usage from* → *CLI*). Unlike `weigh`, every way it can fail is
    /// reported as itself: there is no other route's reason to stand
    /// instead, and a pinned route that fails quietly is a setting that lies.
    static func cliOnly(_ cli: CLIAnswer, now: Date = Date()) -> ProviderUsage {
        switch cli {
        case .windows:
            return weigh(server: .unavailable(.antigravity, reason: .loading), cli: cli, now: now)
        case .noLimits:
            return ProviderUsage.unavailable(.antigravity, reason: .noLimitsReported).recording(.antigravityCLI)
        case .failed(let reason), .notAsked(let reason):
            return ProviderUsage.unavailable(.antigravity, reason: reason).recording(.antigravityCLI)
        }
    }

    /// The part of the CLI's JSON envelope Pulse reads. The envelope also has
    /// a tab-separated `response` text, whose percentages are rounded, and a
    /// token `usage` block that is all zeroes for a slash command.
    struct CLIReply: Decodable {
        struct Bucket: Decodable {
            let id: String?
            let window: String?
            let remainingFraction: Double?
            let resetTime: String?

            enum CodingKeys: String, CodingKey {
                case id, window
                case remainingFraction = "remaining_fraction"
                case resetTime = "reset_time"
            }
        }

        struct Group: Decodable {
            let name: String?
            let buckets: [Bucket]?
        }

        struct Usage: Decodable {
            let groups: [Group]?

            /// The same shape the language server answers, so both routes go
            /// through one mapping and cannot drift apart.
            var asQuotaReply: Reply {
                Reply(response: Reply.Response(groups: (groups ?? []).map { group in
                    Reply.Group(
                        displayName: group.name,
                        buckets: (group.buckets ?? []).map { bucket in
                            Reply.Bucket(
                                bucketId: bucket.id,
                                window: bucket.window,
                                remainingFraction: bucket.remainingFraction,
                                resetTime: bucket.resetTime
                            )
                        }
                    )
                }))
            }
        }

        struct Command: Decodable {
            let name: String?
            let data: Usage?
        }

        let status: String?
        let command: Command?
    }
}
