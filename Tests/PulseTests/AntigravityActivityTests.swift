import Foundation
import Testing
@testable import Pulse

@Suite("Antigravity local data is not read")
struct AntigravityActivityTests {
    @Test("Activity and spend discovery do not scan Antigravity's private stores")
    func doesNotScan() throws {
        let home = try EditorTestSupport.temporary("antigravity-no-local-stores")
        for name in ["antigravity", "antigravity-cli", "antigravity-ide"] {
            try FileManager.default.createDirectory(
                at: home.appending(path: ".gemini/\(name)/conversations"),
                withIntermediateDirectories: true
            )
        }
        let cache = home.appending(path: ".cache/tokscale/antigravity-cache/sessions")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        #expect(AgentActivity.roots(for: .antigravity, home: home).isEmpty)
        for agent in [SpendAgent.antigravity, .antigravityCLI, .antigravityIDE] {
            #expect(agent.stores(home: home, environment: ["XDG_CACHE_HOME": home.appending(path: ".cache").path]).isEmpty)
        }
    }
}
