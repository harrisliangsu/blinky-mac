import Foundation
import Testing
@testable import Pulse

@Suite("Antigravity public reset announcements")
struct AntigravityResetAnnouncementsTests {
    private func feed(scheduled: String = "null", watch: String = "null", upstream: String = """
        {"ok": true, "stale": false}
        """) -> Data {
        Data("""
        {
          "data": {
            "latest_reset": {"id": "codex-global", "announced_at": "2026-12-02T01:00:00Z"},
            "providers": {
              "antigravity": {
                "latest_reset": {"id": "agy-gemini", "reset_type":"unspecified", "announced_at": "2026-12-01T06:19:52.000Z", "text": "Gemini reset"},
                "scheduled_reset": \(scheduled),
                "active_watch": \(watch),
                "upstream": \(upstream)
              }
            }
          }
        }
        """.utf8)
    }

    @Test func usesOnlyTheAntigravityFeed() throws {
        let status = try #require(CodexResetStatus.parse(feed(), source: .antigravity))
        #expect(status.latest?.id == "agy-gemini")
        #expect(status.latest?.text == "Gemini reset")
        #expect(status.latest?.resetType == "")
        #expect(status.card == .empty)
        #expect(status.explicitReset == nil)
        #expect(CodexResetStatus.parse(feed())?.latest?.id == "codex-global")
    }

    @Test func scheduleAndWindowAreNotInterchangeable() throws {
        let date = "2026-12-03T06:00:00Z"
        let watch = """
        {"level":"strong","forecast_window":"within 24h","expires_at":"\(date)"}
        """
        let forecast = try #require(CodexResetStatus.parse(feed(watch: watch), source: .antigravity))
        #expect(forecast.watch?.windowEnds == CodexResetDates.parse(date))
        #expect(forecast.explicitReset == nil)
        let confirmed = try #require(CodexResetStatus.parse(
            feed(scheduled: """
            {"id":"agy-plan","scheduled_for":"\(date)"}
            """, watch: watch), source: .antigravity))
        #expect(confirmed.explicitReset == CodexResetDates.parse(date))
    }

    @Test func missingAndStaleUpstreamsAreFailuresNotEmptyPredictions() {
        #expect(CodexResetStatus.parse(Data(#"{"data":{"providers":{}}}"#.utf8), source: .antigravity) == nil)
        #expect(CodexResetStatus.parse(feed(upstream: #"{"ok":true,"stale":true}"#), source: .antigravity) == nil)
        #expect(CodexResetStatus.parse(feed(upstream: #"{"ok":false,"stale":false}"#), source: .antigravity) == nil)
    }

    @Test func usesAnonymousPublicEndpointAndServerBackoff() {
        let request = CodexResetClient.request(etag: "prior", source: .antigravity)
        #expect(request.url?.absoluteString == "https://allresets.com/api/v1/status")
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "If-None-Match") == "prior")
        let reply = CodexResetReply.interpret(statusCode: 429, headers: ["Retry-After": "300"],
                                               body: Data(), source: .antigravity)
        #expect(reply.payload == .failed)
        #expect(reply.retryAfter == 300)
    }
}
