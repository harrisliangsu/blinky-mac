// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import Foundation

/// Classifies only failures printed by the CLI. Blinky does not open login
/// pages, accept authorization codes or manage Antigravity credentials.
enum AntigravityLoginTranscript {
    /// Whether this output is `agy` asking for a sign-in rather than reporting
    /// usage. A successful `/usage` document does not say these things.
    static func asksToSignIn(_ text: String) -> Bool {
        let folded = text.lowercased()
        return folded.contains("authentication required")
            || folded.contains("please visit the url")
            || folded.contains("not signed in")
            || folded.contains("sign in to continue")
    }

    /// Whether Google or `agy` refused the account because of where its Terms
    /// of Service say it is. Antigravity does not serve every region; opening
    /// the page again does not change that.
    static func unsupportedRegion(_ text: String) -> Bool {
        let folded = text.lowercased()
        let phrases = [
            "not available in your country",
            "not available in your region",
            "not available in your location",
            "not available in this country",
            "not available in this region",
            "isn't available in your",
            "is not available in your",
            "not supported in your",
            "unsupported region",
            "unsupported country",
            "country is not supported",
            "region is not supported",
            "terms of service country",
            "所在的地区",
            "所在地区",
            "所在的國家",
            "所在國家",
            "不支持的地区",
            "不支持的地區",
        ]
        return phrases.contains { folded.contains($0.lowercased()) }
    }

}

/// Coalesce simultaneous quota checks and pause background retries after a sign-in
/// or region refusal. The user can sign in directly in Google's CLI.
actor AntigravitySession {
    static let shared = AntigravitySession()
    private var probeTask: Task<AntigravityUsageService.CLIAnswer, Never>?
    private var hold: (reason: ProviderUsage.Unavailability, until: Date)?

    func probe(_ body: @escaping @Sendable () async -> AntigravityUsageService.CLIAnswer)
        async -> AntigravityUsageService.CLIAnswer {
        if let probeTask { return await probeTask.value }
        if let hold, Date() < hold.until { return .failed(hold.reason) }

        let task = Task { await body() }
        probeTask = task
        let answer = await task.value
        probeTask = nil
        if case .failed(let reason) = answer,
           reason == .antigravitySignInRequired || reason == .antigravityUnsupportedRegion {
            hold = (reason, Date().addingTimeInterval(15 * 60))
        } else {
            hold = nil
        }
        return answer
    }
}
