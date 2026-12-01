import Foundation
import Testing
@testable import Pulse

@Suite("Antigravity official route gate")
struct AntigravityOfficialRouteTests {
    @Test("No personal read without explicitly selecting CLI", arguments: [UsageSource.automatic, .desktopApp, .endpoint])
    func blocksUnofficialOrUnselectedRoute(source: UsageSource) async {
        let status = await AntigravityUsageService().fetch(source: source, locateCLI: {
            Issue.record("Do not locate a process on this route")
            return nil
        }, ask: { _ in
            Issue.record("Do not start a process on this route")
            return .noLimits
        })
        #expect(status.state == .unavailable(.antigravityNotRunning))
    }

    @Test("Only CLI can be explicitly selected for personal usage")
    func allowedSources() {
        #expect(UsageSource.options(for: AccountKey(.antigravity)) == [.automatic, .tooling])
    }

    @Test("A scheduled refresh never starts a CLI even when selected")
    func backgroundNeverLaunchesCLI() async {
        let status = await AntigravityUsageService().fetch(source: .tooling, locateCLI: {
            Issue.record("A timer must not locate the CLI.")
            return nil
        }, ask: { _ in
            Issue.record("A timer must not launch the CLI.")
            return .noLimits
        })
        #expect(status.state == .unavailable(.antigravityManualRefresh))
    }

    @Test("Explicit CLI quota routes through the official command adapter")
    func cliEnabled() async {
        let binary = URL(fileURLWithPath: "/fake/agy")
        let status = await AntigravityUsageService().fetch(source: .tooling, explicitlyRequested: true, locateCLI: { binary }, ask: {
            #expect($0 == binary)
            return .noLimits
        })
        #expect(status.state == .unavailable(.noLimitsReported))
        #expect(status.attempts.first?.route == .antigravityCLI)
    }

    @Test("Sign-in failures point to the user's terminal, without starting OAuth")
    func officialSignInRemedy() {
        #expect(ConnectionRemedy.forReason(.antigravitySignInRequired, account: AccountKey(.antigravity)) == .copyCommand("agy"))
    }
}
