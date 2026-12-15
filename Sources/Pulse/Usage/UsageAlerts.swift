// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import Foundation
import Observation
import UserNotifications

/// How full a limit has to get before Pulse says something unprompted.
///
/// A list rather than a free number: the point of the setting is to pick the
/// moment you want to hear about, and four of them cover it. `off` is the
/// default, because a menu-bar app that starts posting notifications on its
/// own the day you install it has changed what you agreed to.
enum AlertThreshold: Int, CaseIterable, Identifiable, Sendable {
    case off = 0
    case seventyFive = 75
    case eighty = 80
    case ninety = 90
    case ninetyFive = 95

    static let `default` = AlertThreshold.off

    var id: Int { rawValue }

    /// Nil when nothing is to be said about a limit at all.
    var percent: Int? { self == .off ? nil : rawValue }

    /// Not run through `localized`: a bare percentage is a numeral and a sign,
    /// not a sentence, and a key of `"%@%"` is a format string with a stray
    /// trailing `%` in it — which is exactly the sort of thing that formats
    /// into something else on somebody else's machine.
    var title: String {
        self == .off ? .localized("Off") : "\(rawValue)%"
    }
}

/// One thing worth interrupting somebody for.
///
/// Deliberately few, and every one of them is something you would want to know
/// **while looking at something else** — which is the whole test for whether
/// it belongs here rather than on the card. A limit you are about to run into,
/// one you have run into, one that has come back, and a reading that has
/// stopped arriving so the panel is quietly showing yesterday's figures.
struct UsageAlert: Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        /// Went past the figure the user asked to be told about.
        case approaching(percent: Int)
        /// The provider says it is spent — its own word, not a rounding of
        /// ours. See `UsageWindow.isExhausted`.
        case spent
        /// A window Pulse had already warned about has turned over.
        case reset
        /// A window turned over and the user asked for ribbons. Not posted
        /// as a notification — see `ResetCelebration`.
        case celebration
        /// A prepaid balance fell below the figure the user asked to be told
        /// about. Money, not a percentage: these providers report no allowance
        /// to take a percentage of.
        case lowBalance(remaining: String)
        /// Several passes in a row failed to produce a current reading. The
        /// reason when there is one; nil when the fetch simply failed and the
        /// cache answered in its place.
        case unreadable(ProviderUsage.Unavailability?)
        /// Time left until the pace runs the limit out, inside one stage.
        /// `stage` is that stage's memory key, so two stages are two notices
        /// and editing the hours is a new one.
        case exhaustion(stage: String, remaining: TimeInterval)
        /// The pace runs out before the reset. Separate from the stages, and
        /// off unless the reader asks.
        case exhaustionBeforeReset(remaining: TimeInterval)
    }

    let account: AccountKey
    let kind: Kind
    /// The limit it is about, or nil when it is about the account as a whole.
    let window: UsageWindow?

    /// Stable per (account, limit, thing being said), so macOS replaces an
    /// earlier notice of the same kind instead of stacking a column of them.
    /// The reset time is part of a reset's identity — two different windows
    /// turning over are two different pieces of news.
    var identifier: String {
        let limit = window?.id ?? "-"
        let what: String = switch kind {
        case .approaching(let percent): "approaching-\(percent)"
        case .spent: "spent"
        case .reset: "reset-\(Int(window?.resetsAt?.timeIntervalSince1970 ?? 0))"
        case .celebration: "celebration-\(Int(window?.resetsAt?.timeIntervalSince1970 ?? 0))"
        case .lowBalance: "low-balance"
        case .unreadable: "unreadable"
        case .exhaustion(let stage, _): "exhaustion-\(stage)"
        case .exhaustionBeforeReset: "exhaustion-before-reset"
        }
        return "\(account.id)|\(limit)|\(what)"
    }
}

/// What Pulse has already said, so that it does not say it again.
///
/// Persisted, and that is not a detail. Pulse starts at login and is running
/// while the Mac sleeps, so "have I already mentioned this" cannot live in
/// memory alone: every relaunch would re-announce whatever was already over
/// the line, which is precisely the behaviour that makes people switch
/// notifications off and never switch them back on.
struct AlertMemory: Codable, Sendable, Equatable {
    /// What was last seen of one limit.
    struct Window: Codable, Sendable, Equatable {
        /// The highest step already announced for the window that is currently
        /// open, or 0 for nothing said yet. Cleared when the window turns over.
        var announced = 0
        /// The reading the previous pass saw, so a turnover can be spotted.
        var fraction = 0.0
        var resetsAt: Date?
        /// Provider-reported grant identity, separate from the stable row id
        /// and from any reset date. A change between two known identities
        /// re-arms the threshold without announcing a reset. Missing on older
        /// saved memory, and adopted the first time it appears.
        var cycleID: String?
        /// A candidate turnover waiting for a second live reading.
        ///
        /// Codex can briefly report 0% used without the window having turned
        /// over. Firing on that one sample is how the ribbons played when
        /// nothing had reset. A drop while the stated reset time holds still
        /// has to show up twice; a clock that merely slides is not a refill.
        var pendingReset = false
        /// Stage memory keys already spoken for this window. Cleared when the
        /// window turns over, and not when the estimate bounces back over the
        /// line: that bounce is how a weekly pace re-announces itself all afternoon.
        var exhaustionStages: [String] = []
        /// The before-reset notice has been said for this window.
        var exhaustionBeforeReset = false
        /// The reset clock ribbons have already played for.
        ///
        /// The last fraction is not this record. A later poll can report the
        /// pre-reset figure again — Grok's period reply can, and so can any
        /// other provider on this path — and that rewinds the baseline, so
        /// the same turnover looks new. A clock that has not moved on by a
        /// real window is the one already played. Nil until ribbons play,
        /// and absent from a file written before this was recorded.
        var celebratedResetsAt: Date?
        /// When ribbons last played. The identity when the provider states
        /// no reset clock, so a bounce cannot be told from a later turnover
        /// by a date. Nil until ribbons play.
        var celebratedAt: Date?

        enum CodingKeys: String, CodingKey {
            case announced, fraction, resetsAt, cycleID, pendingReset
            case exhaustionStages, exhaustionBeforeReset
            case celebratedResetsAt, celebratedAt
        }

        init(
            announced: Int = 0,
            fraction: Double = 0,
            resetsAt: Date? = nil,
            cycleID: String? = nil,
            pendingReset: Bool = false,
            exhaustionStages: [String] = [],
            exhaustionBeforeReset: Bool = false,
            celebratedResetsAt: Date? = nil,
            celebratedAt: Date? = nil
        ) {
            self.announced = announced
            self.fraction = fraction
            self.resetsAt = resetsAt
            self.cycleID = cycleID
            self.pendingReset = pendingReset
            self.exhaustionStages = exhaustionStages
            self.exhaustionBeforeReset = exhaustionBeforeReset
            self.celebratedResetsAt = celebratedResetsAt
            self.celebratedAt = celebratedAt
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            announced = try container.decodeIfPresent(Int.self, forKey: .announced) ?? 0
            fraction = try container.decodeIfPresent(Double.self, forKey: .fraction) ?? 0
            resetsAt = try container.decodeIfPresent(Date.self, forKey: .resetsAt)
            cycleID = try container.decodeIfPresent(String.self, forKey: .cycleID)
            pendingReset = try container.decodeIfPresent(Bool.self, forKey: .pendingReset) ?? false
            exhaustionStages = try container.decodeIfPresent([String].self, forKey: .exhaustionStages) ?? []
            exhaustionBeforeReset = try container.decodeIfPresent(Bool.self, forKey: .exhaustionBeforeReset) ?? false
            celebratedResetsAt = try container.decodeIfPresent(Date.self, forKey: .celebratedResetsAt)
            celebratedAt = try container.decodeIfPresent(Date.self, forKey: .celebratedAt)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(announced, forKey: .announced)
            try container.encode(fraction, forKey: .fraction)
            try container.encodeIfPresent(resetsAt, forKey: .resetsAt)
            try container.encodeIfPresent(cycleID, forKey: .cycleID)
            try container.encode(pendingReset, forKey: .pendingReset)
            try container.encode(exhaustionStages, forKey: .exhaustionStages)
            try container.encode(exhaustionBeforeReset, forKey: .exhaustionBeforeReset)
            try container.encodeIfPresent(celebratedResetsAt, forKey: .celebratedResetsAt)
            try container.encodeIfPresent(celebratedAt, forKey: .celebratedAt)
        }
    }

    struct Account: Codable, Sendable, Equatable {
        var windows: [String: Window] = [:]
        /// Consecutive passes that could not produce a current reading.
        var failures = 0
        /// Whether this run of failures has already been reported. Cleared by
        /// the first reading that works, so a provider that comes and goes is
        /// mentioned once per outage rather than once per pass.
        var reportedFailure = false
        /// The low-balance figure already warned about, or nil for nothing
        /// said.
        ///
        /// **The threshold rather than a flag**, so that raising the line
        /// warns again about a balance that was already under the old one —
        /// somebody who moves it from ¥5 to ¥50 is asking a new question and
        /// deserves an answer. Cleared when the balance climbs back over,
        /// which is a top-up.
        var lowBalanceWarnedFor: Double?
    }

    /// Keyed by account id, like every other stored table — see `AccountKey`.
    var accounts: [String: Account] = [:]

    /// How many failed passes before saying so.
    ///
    /// Three, against an interval of 2 to 30 minutes, is between six minutes
    /// and an hour and a half of silence. One failed pass is not news: every
    /// one of these endpoints is undocumented, and a dropped connection or a
    /// rate limit answers for itself on the next tick. Three in a row is a
    /// thing that is not going to fix itself.
    static let failuresBeforeSaying = 3

    /// How old the figures on the panel have to be before a `.stale` reading
    /// counts against the account.
    ///
    /// **`.stale` on its own is not a failure**, which is the trap here.
    /// `UsageCache.reconciled` hands back a stale reading for a *successful*
    /// fetch too: the status-line route calls its capture live for ten minutes,
    /// so a perfectly good capture can be older than what the endpoint banked a
    /// minute ago, and the newer banked one is returned instead — marked stale,
    /// every pass, for an account that is working. Counting that would have put
    /// "Claude Code can't be read" on screen for the one provider most likely to
    /// hit it.
    ///
    /// So the question asked of a stale reading is not "did the fetch fail" —
    /// which it cannot answer, the reason having been swallowed by the fallback
    /// — but the one the user actually cares about: **are the figures on the
    /// panel getting old**. Half an hour is the top of the adaptive interval, so
    /// anything past it has missed at least one pass it was due.
    static let stalenessBeforeSaying: TimeInterval = 1800

    /// What to say about one reading, if anything — and the record of having
    /// said it.
    ///
    /// **Pure, apart from its own `self`.** Everything it decides comes from
    /// the reading, the memory, and the settings; nothing here reads the
    /// clock, the disk, or the notification centre. That is what makes the
    /// rules below arguable at all.
    /// `staleMeansFailure` is false for a route that only produces a reading
    /// while the tool is being *used*. Claude Code's status line is a push:
    /// its capture is marked stale ten minutes after the last response, which
    /// says the user stopped working, not that a check failed. Counted as an
    /// outage it posted "the last few checks didn't get through" over a route
    /// where every check got through — an alert about something Pulse did not
    /// witness, which is the one thing the rules here exist to prevent.
    mutating func alerts(
        for reading: ProviderUsage,
        raw rawState: ProviderUsage.State,
        as account: AccountKey,
        threshold: AlertThreshold,
        announcesReset: Bool,
        announcesFailure: Bool,
        celebratesReset: Bool = false,
        celebratesHourlyReset: Bool = false,
        /// The balance to warn below, or nil for no warning on this account.
        lowBalance: Double?,
        staleMeansFailure: Bool,
        /// Time-to-empty stages, and the separate before-reset notice.
        /// Both stay quiet when the account is outside the forecast list.
        announcesExhaustion: Bool = false,
        exhaustionStages: [ExhaustionStage] = [],
        announcesBeforeReset: Bool = false,
        now: Date
    ) -> [UsageAlert] {
        var record = accounts[account.id] ?? Account()
        var produced: [UsageAlert] = []

        /// One more pass that produced nothing current, and the one sentence
        /// about it if this is the third.
        func countFailure(_ reason: ProviderUsage.Unavailability?) {
            record.failures += 1
            guard announcesFailure,
                  record.failures >= Self.failuresBeforeSaying,
                  !record.reportedFailure
            else { return }

            record.reportedFailure = true
            produced.append(UsageAlert(account: account, kind: .unreadable(reason), window: nil))
        }

        /// The provider answered. Whatever it said, it can be reached.
        func succeeded() {
            record.failures = 0
            record.reportedFailure = false
        }

        // **Classified on the *raw* fetch, not on what is being shown.**
        // `UsageCache.reconciled` replaces a failed fetch with the last good
        // figures marked `.stale`, which is right for the panel and destroys
        // the evidence here: quitting Antigravity produced
        // `.antigravityNotRunning` — a reason the rules deliberately spare —
        // and the cache handed on a `.stale` reading that aged into "the last
        // few checks didn't get through" about an app that had simply been
        // closed. The tests missed it because they fed the state machine
        // directly; the live path goes service → cache → here.
        switch rawState {
        case .live:
            succeeded()

        case .stale:
            // A service that reports its own staleness rather than a cache
            // standing in for it — Claude Code's status-line capture is the
            // only one. Judged on the age of the figures, and only where
            // staleness can mean failure at all.
            guard staleMeansFailure,
                  let observedAt = reading.observedAt,
                  now.timeIntervalSince(observedAt) > Self.stalenessBeforeSaying
            else { break }
            countFailure(nil)

        case .unavailable(let reason):
            switch Self.standing(of: reason) {
            case .failure:
                if case .stale = reading.state,
                   let observedAt = reading.observedAt,
                   now.timeIntervalSince(observedAt) <= Self.stalenessBeforeSaying {
                    break
                }
                countFailure(reason)
            case .answered: succeeded()
            case .neutral: break
            }
        }

        // **Money, and judged on live readings only** — the same rule as the
        // limits below and for the same reason: a stale reading carries
        // whatever the cache last banked, and warning from it would announce a
        // balance the account may have topped up since.
        //
        // Separate from `threshold` because it answers a different question.
        // These providers report no allowance to take a percentage of; what
        // there is to warn about is the money running out.
        if let lowBalance,
           case .live = rawState, case .live = reading.state,
           let remaining = reading.creditRemaining,
           let formatted = reading.creditBalance {
            if remaining.amount < lowBalance {
                if record.lowBalanceWarnedFor != lowBalance {
                    record.lowBalanceWarnedFor = lowBalance
                    produced.append(UsageAlert(
                        account: account,
                        kind: .lowBalance(remaining: formatted),
                        window: nil
                    ))
                }
            } else {
                // Back over the line — a top-up, or the line moved down.
                // Either way the next crossing is news again.
                record.lowBalanceWarnedFor = nil
            }
        }

        // **Limits are judged on live readings only.** A stale reading carries
        // whatever the cache last banked, which can be *lower* than the figure
        // already recorded here — and a figure that falls is how a reset is
        // detected. Running the cache through these rules would announce a
        // reset every time the network hiccuped.
        //
        // Ribbons still need this loop when the threshold is Off: they fire
        // on the same unambiguous evidence, without a prior warning.
        guard case .live = rawState, case .live = reading.state,
              threshold != .off || celebratesReset || announcesExhaustion,
              let observedAt = reading.observedAt,
              now.timeIntervalSince(observedAt) <= UsageCache.maximumAge else {
            accounts[account.id] = record
            return produced
        }

        // Remaining-time notices follow the weekly limit, or the longest
        // other limit when there is no weekly one. A five-hour window is
        // never one of them. The percentage track above still sees every limit.
        let exhaustionWindows = Set(ExhaustionEstimate.windows(in: reading.windows).map(\.id))

        // `current` drops a window whose reset has passed, and a whole-bucket
        // expiry the profile treats as the window's end. A previously live
        // snapshot can outlast its window between polls.
        for window in reading.current(at: now)?.windows ?? [] {
            let seen = record.windows[window.id]
            // First sighting starts at nothing announced, so a limit that is
            // *already* past the line is said once, now.
            //
            // The alternative — record where it stands and stay quiet until it
            // moves up a step — was tried and is wrong. Someone who switches
            // this on at 93% of their week gets silence and then a wall, which
            // is the feature failing at the only job it has. The burst it was
            // guarding against does not exist at the scale it imagined: this
            // is at most one notification per limit, ever, and only for limits
            // already over the chosen line.
            //
            // The copy is a status, not an event — "92% used", never "just
            // passed 90%" — so it is true whenever it is read, including for a
            // figure that has been true for days.
            var memory = seen ?? Window()

            if let cycle = window.cycleID, let previous = seen?.cycleID, cycle != previous {
                // A new grant on the same row. Re-arm the threshold and the
                // time-to-empty notices without calling the change a reset,
                // and take this reading as the new baseline so the drop from
                // the old grant is not later read as a refill.
                memory.announced = 0
                memory.pendingReset = false
                memory.exhaustionStages = []
                memory.exhaustionBeforeReset = false
                memory.fraction = window.usedFraction
                memory.resetsAt = window.resetsAt
            } else if let seen {
                let jump: TimeInterval = {
                    guard let new = window.resetsAt, let old = seen.resetsAt else { return 0 }
                    return new.timeIntervalSince(old)
                }()
                // A real turnover jumps by a large share of the window.
                // Codex (and Spark) push `resetsAt` by a few minutes on every
                // poll — CodexBar treats that as the same window, not a new
                // one. A minute of slack was how the ribbons played twice.
                //
                // The reset watch asks `UsageWindow.hasTurnedOver` for a
                // lighter "something changed" signal; ribbons and reset
                // notifications keep this stricter two-sighting rule so a
                // Codex glitch does not throw confetti.
                let significantJump = Self.isNewResetClock(jump, windowSeconds: window.windowSeconds)
                let emptied = seen.fraction - window.usedFraction >= 0.4
                // Said only when the evidence is unambiguous. A few points of
                // drift is not a reset: a rolling window — Kimi's week, which
                // can reset anywhere inside it — slides down without anything
                // having turned over. A clock that inches forward *without*
                // the tank emptying is not one either. A forty-point drop
                // while the stated reset time holds still (or only slides a
                // little) is a glitch until it shows up twice — Codex has
                // read 0% used without refilling.
                // **Never for a balance.** `Kind.balance` is prepaid credit;
                // switching DeepSeek's denominator must not announce a reset.
                let confirmed = window.kind != .balance && (
                    emptied && significantJump
                    || emptied && seen.resetsAt == nil
                    || emptied && window.resetsAt == nil
                    || emptied && seen.pendingReset
                )

                // **The step is cleared by the same evidence that would
                // announce, not by the drop alone.** Clearing on any 5-point
                // dip re-armed a window that had not reset: a rolling weekly
                // allowance oscillating across the line — 95%, 89%, 93% — was
                // announced at 95, said nothing at 89, and then announced
                // again at 93, for as long as it wobbled. "At most one
                // notification per limit" was written on the tin and was not
                // what it did.
                if confirmed {
                    // And only for a limit that was worth mentioning on the way
                    // up. "Your 5-hour window reset" about a window that never
                    // got past 12% is a notification about nothing.
                    if announcesReset, seen.announced > 0 {
                        produced.append(UsageAlert(account: account, kind: .reset, window: window))
                    }
                    // Ribbons are the opposite: they name the provider so you
                    // can tell who came back, whether or not you were warned.
                    // Five-hour windows stay off unless the reader asked:
                    // they roll several times a day. Zhipu and Kimi's short
                    // quota is that switch. Codex's sliding session clock is
                    // still refused above, not by dropping the kind.
                    //
                    // One turnover, one play. Recording the new fraction is
                    // not enough: the next poll can put the old figure back,
                    // and the one after that is then a fresh drop on the same
                    // clock. Grok's weekly pool did this; every provider is
                    // judged here, so the record is the clock, not the product.
                    if celebratesReset,
                       window.kind.celebratesReset(includingFiveHour: celebratesHourlyReset),
                       !Self.alreadyCelebrated(window, memory: memory, now: now) {
                        produced.append(UsageAlert(account: account, kind: .celebration, window: window))
                        memory.celebratedAt = now
                        if let clock = window.resetsAt,
                           memory.celebratedResetsAt.map({ clock > $0 }) ?? true {
                            memory.celebratedResetsAt = clock
                        }
                    }
                    memory.announced = 0
                    memory.pendingReset = false
                    memory.fraction = window.usedFraction
                    memory.resetsAt = window.resetsAt
                    // A new window may cross a stage again. Clearing on a dip
                    // would not: the estimate wobbles, and the notice would
                    // come back every time it did.
                    memory.exhaustionStages = []
                    memory.exhaustionBeforeReset = false
                } else if emptied {
                    // Hold the *pre-drop* baseline so a rebound is compared
                    // against the high figure, not against the glitch.
                    memory.pendingReset = true
                } else {
                    memory.pendingReset = false
                    memory.fraction = window.usedFraction
                    memory.resetsAt = window.resetsAt
                }
            } else {
                memory.fraction = window.usedFraction
                memory.resetsAt = window.resetsAt
            }

            if threshold != .off,
               let step = Self.step(for: window, threshold: threshold),
               step > memory.announced {
                memory.announced = step
                produced.append(
                    UsageAlert(
                        account: account,
                        kind: step >= 100 ? .spent : .approaching(percent: step),
                        window: window
                    )
                )
            }

            if announcesExhaustion, exhaustionWindows.contains(window.id) {
                Self.noteExhaustion(
                    of: window,
                    into: &memory,
                    produced: &produced,
                    account: account,
                    stages: exhaustionStages,
                    announcesBeforeReset: announcesBeforeReset,
                    now: now
                )
            }

            if let cycle = window.cycleID { memory.cycleID = cycle }
            record.windows[window.id] = memory
        }

        accounts[account.id] = record
        return produced
    }

    /// Whether `jump` is a later turnover rather than the same clock sliding.
    ///
    /// More than half an hour, and more than a quarter of the window. A
    /// session clock that moves by the poll interval is not a new period; a
    /// week that moves on by a week is.
    private static func isNewResetClock(_ jump: TimeInterval, windowSeconds: Int) -> Bool {
        jump > resetHorizon(windowSeconds)
    }

    /// How far a reset clock has to move before it is a different turnover.
    private static func resetHorizon(_ windowSeconds: Int) -> TimeInterval {
        max(30 * 60, TimeInterval(max(windowSeconds, 0)) * 0.25)
    }

    /// Whether ribbons have already played for this turnover.
    ///
    /// A stated reset clock is the identity. The same instant, a slide
    /// inside `resetHorizon`, or an earlier period reported again are the
    /// one already played. A clock that has moved on by a real window is
    /// the next one. When the provider states no clock, the identity is the
    /// time ribbons played, and it holds for that same quarter-window so a
    /// figure that bounces back up and down does not play again before a
    /// later turnover can be told apart.
    private static func alreadyCelebrated(_ window: UsageWindow, memory: Window, now: Date) -> Bool {
        let horizon = resetHorizon(window.windowSeconds)
        if let clock = window.resetsAt, let celebrated = memory.celebratedResetsAt {
            return clock.timeIntervalSince(celebrated) <= horizon
        }
        guard let celebratedAt = memory.celebratedAt else { return false }
        return now.timeIntervalSince(celebratedAt) <= horizon
    }

    /// One notice per stage the pace has already reached, and one for the
    /// before-reset sentence. A stage already recorded stays recorded until
    /// the window turns over: the estimate crossing back over the line is
    /// not a new question.
    private static func noteExhaustion(
        of window: UsageWindow,
        into memory: inout Window,
        produced: inout [UsageAlert],
        account: AccountKey,
        stages: [ExhaustionStage],
        announcesBeforeReset: Bool,
        now: Date
    ) {
        // Spent is the percentage track's word, when that track is on. A
        // time of zero here would be a second notice about a limit that is
        // already gone.
        guard !window.isExhausted, window.usedFraction < 1 else { return }
        guard let reading = BurnRate.reading(for: window, now: now),
              reading.exhaustsBeforeReset,
              let seconds = reading.timeToExhaustion
        else { return }
        // Inside the early floor the card still shows this pace, and says
        // the figure is only a guide. A notice would state it as a fact.
        // It speaks once the floor has passed and the same arithmetic no
        // longer carries that note.
        guard !reading.earlyPace else { return }

        for stage in stages.sorted(by: { $0.remaining > $1.remaining }) {
            let key = stage.memoryKey
            guard seconds <= stage.remaining, !memory.exhaustionStages.contains(key) else { continue }
            memory.exhaustionStages.append(key)
            produced.append(UsageAlert(
                account: account,
                kind: .exhaustion(stage: key, remaining: seconds),
                window: window
            ))
        }

        if announcesBeforeReset, !memory.exhaustionBeforeReset {
            memory.exhaustionBeforeReset = true
            produced.append(UsageAlert(
                account: account,
                kind: .exhaustionBeforeReset(remaining: seconds),
                window: window
            ))
        }
    }

    /// The highest step this window has reached: the chosen threshold, 100, or
    /// neither.
    ///
    /// **100 is the provider's word, not arithmetic.** `isExhausted` is what
    /// the provider reports; the fraction is only allowed to reach 100 by
    /// rounding *down*, so 99.6% stays 99. Pulse saying "spent" about a limit
    /// that still has something in it is the same invention as a made-up
    /// percentage, told at the worst possible moment.
    private static func step(for window: UsageWindow, threshold: AlertThreshold) -> Int? {
        // A balance reaching 100% is arithmetic against a denominator that is
        // Pulse's own observation or the reader's own typed figure — never
        // DeepSeek's. `is_available` is the only thing that may say an account
        // is spent, which is what the provider's own doc promises, and this is
        // where that promise is kept: a ¥100 full-tank with the balance at zero
        // announced "This limit is spent" while the account could still pay.
        // A top-up pack joins the balance here for the same reason: it is
        // prepaid rather than granted, its fraction moves when a pack is
        // bought, and nothing but the provider's own word may call it spent.
        // And so does a limit whose reader gives the provider's verdict both
        // ways (`reportsExhaustion`): TrustedRouter's alert-only budget at
        // 100% stops nothing. `UsageWindow.fullMeansSpent` is the one rule,
        // and the ring reads the same one.
        let floor = Int((window.usedFraction * 100).rounded(.down))
        let reached = window.isExhausted ? 100 : (window.fullMeansSpent ? floor : min(99, floor))
        if reached >= 100 { return 100 }
        if let percent = threshold.percent, reached >= percent { return percent }
        return nil
    }

    /// What a reading with no figures in it does to a run of failures.
    ///
    /// **Three outcomes, not two.** Splitting only into "counts" and "doesn't"
    /// left a *successful* answer — the provider replied and has no limits to
    /// report — neither counting nor clearing, so it could sit in the middle of
    /// a run of real failures without breaking it, and could leave
    /// `reportedFailure` stuck true so the next genuine outage said nothing.
    enum Standing {
        /// Something that was working has stopped.
        case failure
        /// The provider answered. Whatever else is true, it can be reached.
        case answered
        /// Neither: a setup step nobody has taken, or an app that is not open.
        /// True until somebody acts, so it is not news — and not evidence
        /// about whether the provider can be reached either.
        case neutral
    }

    /// The question is "did something that was working stop", not "is there
    /// anything to show".
    static func standing(of reason: ProviderUsage.Unavailability) -> Standing {
        switch reason {
        case .claudeLoginExpired, .claudeDesktopKeyRefused, .claudeDesktopSessionExpired,
             .cursorLoginExpired, .cursorKeyRefused, .grokLoginExpired, .grokAccountLoginExpired,
             .kimiLoginExpired, .signedOut, .apiKeyRefused,
             .ollamaSessionExpired, .ollamaPageChanged, .qoderSessionExpired, .xiaomiSessionExpired,
             .stepFunSessionExpired,
             .unreachable, .unreadableReply, .rateLimited, .serverError,
             .codexServerFailed,
             // An extension that answered before and has stopped: the same
             // news as any route going down.
             .extensionTimedOut, .extensionFailed, .extensionSignedOut,
             // A credential that worked and has stopped.
             .sessionExpired, .localLoginExpired:
            .failure

        // The provider replied. "No limits on this plan" and "your Cursor plan
        // doesn't include Grok Bot" are complete answers, and an answer ends
        // an outage as surely as a figure does.
        case .noLimitsReported, .grokBotNotIncluded,
             // Same shape: a key that authenticated, an envelope that parsed,
             // and a complete answer in it. Classed neutral it cleared
             // nothing, so an earlier outage's `reportedFailure` stayed true
             // for the life of the record and the *next* real outage said
             // nothing — the exact failure the three-way split exists to
             // prevent.
             .zaiNoCodingPlan,
             // And the same again for Xiaomi: the session worked and the
             // account simply has no plan on it.
             .xiaomiNoCodingPlan,
             // And for Qoder: the session worked and the account holds no
             // credits. An answer, not an outage. StepFun's no-plan likewise.
             .qoderNoCredits, .stepFunNoPlan,
             .noPlan:
            .answered

        // Never set up, never signed in, or an app that simply is not
        // running. All of them true until somebody does something, and none
        // of them worth a banner on a timer.
        case .loading, .notConnected, .awaitingResponse,
             .signInRequired, .claudeSignInRequired, .claudeDesktopNotSignedIn,
             .codexNotInstalled, .kiroNotInstalled, .kiroVersionUnsupported,
             .kiroSignInRequired, .antigravityNotRunning, .antigravityNotAnswering, .antigravityManualRefresh,
             .antigravitySignInRequired, .antigravityUnsupportedRegion,
             .cursorSignInRequired, .grokSignInRequired, .grokAccountSignInRequired,
             .kimiSignInRequired, .notSignedIn,
             .ollamaSessionMissing, .qoderSessionMissing, .xiaomiSessionMissing, .stepFunSessionMissing,
             .apiKeyMissing, .volcengineCLIMissing, .antigravityCLIMissing, .antigravityCLIOutdated,
             .antigravityCLISettingsBlocked, .volcengineSignInRequired,
             // A program taken out of its folder is a setup change somebody
             // made, not an outage.
             .extensionMissing,
             // "System Proxy Only" holding back because the proxy app was
             // quit: Pulse chose not to ask, so nothing about the provider is
             // known, and every account announcing an outage at once would
             // be a notification about a switch.
             .systemProxyOff,
             // Nothing set up yet, for a profiled provider.
             .sessionMissing, .localLoginMissing, .localAppMissing,
             // The app's own file holds no figures: a fact about what it
             // wrote, not about whether the service is up.
             .localQuotaUnsaved,
             // An app that was never installed or never signed in, which is
             // the same standing as a CLI that is not there: true until
             // somebody does something, and not an outage to announce.
             .devinAppMissing, .devinPlanUnread, .devinOrganizationMissing,
             // A self-hosted service with no address yet, or one whose address
             // Pulse will not send a key to. Both are setup steps nobody has
             // finished, and neither is evidence about whether anything can be
             // reached — nothing was ever asked.
             .serverAddressMissing, .serverAddressRefused:
            .neutral
        }
    }
}

/// Turns readings into notifications, and remembers what it has already said.
///
/// **Nothing is posted unless the user asked for it**, and the three
/// notification switches are separate because the three things are: a limit
/// filling up is a plan for the afternoon, a limit coming back is permission
/// to start again, and a reading that stopped arriving is a fault. Someone
/// can want any one of them without the others. Ribbons are a fourth switch
/// and not a notification.
///
/// Every one of them asks for the **default sound**, and the mute switch is
/// macOS's own per-app "Play sound for notifications".
///
/// This was silent first, on the reasoning that Pulse spends its whole day at
/// the edge of the screen not asking for attention — with a note in the
/// changelog saying to add a sound in System Settings if you wanted one. That
/// note was **wrong**, and wrong in the direction that matters: a notification
/// with no `sound` is delivered silently and the system switch cannot put one
/// back, it can only take away one the app asked for. So the choice was never
/// between quiet and loud; it was between a working off switch in the place
/// people look for it, and no switch at all.
///
/// A banner nobody hears is also the wrong default for these four in
/// particular. Every one of them is something you would want to know *while
/// looking at something else* — that is the test for being here rather than on
/// the card — and a silent banner on a second display, or behind a full-screen
/// window, is a message that was never delivered.
///
/// One rule for all of them rather than sound for the consequential ones: macOS
/// offers one switch per app, so a distinction Pulse drew here would be one
/// nobody could turn off, and one nobody could discover either.
@MainActor
@Observable
final class UsageAlerts {
    /// Whether notifications can be posted at all.
    ///
    /// `UNUserNotificationCenter.current()` does not fail politely without an
    /// app bundle — it raises, and takes the process with it. A `swift run`
    /// build is a bare executable, which is the normal way to work on this
    /// app, so every entry point here is fenced by this and the settings pane
    /// says why the switches do nothing.
    static var isSupported: Bool { Bundle.main.bundleIdentifier != nil }

    /// What the system says, rather than what was asked for. A grant can be
    /// withdrawn in System Settings long after it was given, and a switch that
    /// is on while macOS is dropping everything Pulse posts is a lie.
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    /// The updater keeps its own copy of this, so a scheduled find can decide
    /// without asking the centre again. Called from the same read.
    var onAuthorizationChange: ((UNAuthorizationStatus) -> Void)?

    private let settings: AppSettings
    // Read-only outside this type so tests can verify no warning is consumed during authorization.
    private(set) var memory: AlertMemory
    private(set) var outages: OutageMemory
    /// What has been said before a weekly reset or a credit's expiry
    /// (`ResetReminderMemory`), in `reset-reminders.json`.
    private(set) var reminders: ResetReminderMemory
    private var tapHandler: NotificationTapHandler?
    private var authorizationRequest: Task<Bool, Never>?
    private var outageCheck: Task<Void, Never>?
    private var outageTimer: Task<Void, Never>?
    /// Sleeps until the next reminder stage falls due (`considerReminders`).
    private var reminderTimer: Task<Void, Never>?
    /// The last live reading of each account whose weekly limit is reminded
    /// about, kept in memory only: the first refresh after launch fills it.
    private var weeklyReadings: [String: ProviderUsage] = [:]
    private var expiryReadings: [String: ProviderUsage] = [:]
    /// The last answer about Codex's reset credits, and when it came.
    private var heldCredits = HeldResetCredits()
    typealias ExpiryRedeemer = @MainActor (String, Date, @MainActor () -> Bool) async -> ResetCardRedeemReport
    var redeemExpiryCard: ExpiryRedeemer?
    private var expiryPopup = ExpiryPopup()
    private var expiryScreenReady = true
    private var popupDeadline: ResetDeadline?
    private var redeemingExpiry = false
    private var nextAutomaticPreflight: Date = .distantPast
    private var expiryBook: ExpiryEscalationBook?
    private static let expiryBookKey = "state.expiryEscalationBook"

    func setExpiryScreenReady(_ ready: Bool) {
        expiryScreenReady = ready
        if !ready { expiryPopup.hide() }
        considerReminders()
    }

    private let memoryFile: URL
    private let advanceFile: URL
    private var advance = AdvanceReminderBook()
    private var advanceRetry: Task<Void, Never>?
    private let outageFile: URL
    private let reminderFile: URL

    private static var file: URL {
        PulseStorage.directory.appending(path: "alerts.json")
    }

    private static var outagesFile: URL {
        PulseStorage.directory.appending(path: "status-alerts.json")
    }

    private static var remindersFile: URL {
        PulseStorage.directory.appending(path: "reset-reminders.json")
    }

    init(settings: AppSettings, file: URL = UsageAlerts.file, outageFile: URL = UsageAlerts.outagesFile,
         reminderFile: URL = UsageAlerts.remindersFile) {
        self.settings = settings
        memoryFile = file
        // Both memories have to be stored before either file is read back
        // through `self`: Swift rejects a use of one property while another
        // is still unset. The advance-reminder file keeps its own local
        // name: `reminders` is the reset-reminder memory, not that URL.
        let advanceReminders = file.deletingLastPathComponent().appending(path: "advance-reminders.json")
        advanceFile = advanceReminders
        self.outageFile = outageFile
        self.reminderFile = reminderFile
        reminders = (try? Data(contentsOf: reminderFile))
            .flatMap { try? JSONDecoder().decode(ResetReminderMemory.self, from: $0) } ?? ResetReminderMemory()
        memory = (try? Data(contentsOf: file))
            .flatMap { try? JSONDecoder().decode(AlertMemory.self, from: $0) } ?? AlertMemory()
        outages = (try? Data(contentsOf: outageFile))
            .flatMap { try? JSONDecoder().decode(OutageMemory.self, from: $0) } ?? OutageMemory()
        if let data = try? Data(contentsOf: advanceReminders),
           let stored = try? JSONDecoder().decode(AdvanceReminderBook.Memory.self, from: data) {
            advance.memory = stored
        }
    }

    /// Wires up what happens when one is clicked, and reads the current grant.
    /// Called once at launch — asking for permission is not done here, because
    /// a permission dialog at launch for a feature nobody has switched on is
    /// how an app gets denied for good. The update notice is the exception
    /// that asks later, from About or from a scheduled find, and only while
    /// Notify first is the choice.
    func start(
        openSettings: @escaping @MainActor () -> Void,
        openRecap: @escaping @MainActor (Recap.Period) -> Void = { _ in },
        openUpdate: @escaping @MainActor () -> Void = {},
        openInstalledUpdate: @escaping @MainActor (_ version: String?, _ notes: String?) -> Void = { _, _ in }
    ) {
        guard Self.isSupported else { return }
        installTapHandler(
            openSettings: openSettings,
            openRecap: openRecap,
            openUpdate: openUpdate,
            openInstalledUpdate: openInstalledUpdate
        )

        // The grant first: `checkServices` does nothing while it is unknown, so
        // a first tick ahead of it was a wasted one, and an outage already
        // under way at launch waited five minutes to be said.
        //
        // Then its own clock rather than the refresh pass's, which stretches to
        // half an hour while the Mac sits idle — the moment someone comes back
        // to work is when an outage matters most. Each tick returns at once
        // unless the switch is on and a provider with a page is in use. The
        // sleep is on the continuous clock, so a tick due while the Mac slept
        // comes right after it wakes.
        outageTimer = Task { [weak self] in
            await self?.readAuthorization()
            // Readings that arrived while the grant was unknown were held,
            // not judged.
            self?.considerReminders()
            while !Task.isCancelled {
                self?.checkServices()
                try? await Task.sleep(for: ServiceStatus.checkInterval)
            }
        }
    }

    /// Re-reads the grant. Called when the settings window opens, because that
    /// is the only place `authorization` is shown and it can have been
    /// withdrawn in System Settings at any point since launch.
    ///
    /// Without this the subtitle was read once at launch and never again — so
    /// the row confidently said alerts were on while macOS dropped every one,
    /// which is verbatim the failure the property exists to report.
    func refreshAuthorization() {
        guard Self.isSupported else { return }
        Task { await readAuthorization() }
    }

    /// Asks, if a usage alert is switched on and nobody has been asked yet.
    /// Called from the settings pane the moment a switch goes on. The update
    /// notice asks through `requestUpdateNoticeAuthorization()` instead, and
    /// only while Notify first is the choice.
    func requestAuthorizationIfNeeded() async -> Bool {
        guard Self.isSupported else { return false }
        return await requestAuthorizationIfNeeded {
            await self.performAuthorizationRequest()
        }
    }

    /// What sending a test notification came to.
    enum TestOutcome: Equatable {
        case sent
        /// macOS will not show Blinky's notifications: refused at the prompt,
        /// or turned off in System Settings since.
        case denied
        /// The permission prompt was closed without an answer; pressing
        /// again asks again.
        case undecided
        /// No app bundle (`isSupported`).
        case unsupported
    }

    /// Posts one notification now, on request, so the reader can see that
    /// notifications reach them and how they look.
    ///
    /// **Asks for permission whatever is switched on**, unlike
    /// `requestAuthorizationIfNeeded`: pressing the button is the request.
    /// Not a usage alert and remembered nowhere — the one notification that
    /// is about nothing Pulse saw, because the reader asked for exactly that,
    /// and it says so.
    func sendTest() async -> TestOutcome {
        guard Self.isSupported else { return .unsupported }
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        await readAuthorization()
        if authorization == .notDetermined { return .undecided }
        guard authorization == .authorized || authorization == .provisional else { return .denied }

        let content = UNMutableNotificationContent()
        content.title = "Blinky"
        content.body = .localized("This is a test notification. Blinky's notifications look like this.")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "pulse.test", content: content, trigger: nil)
        do {
            try await center.add(request)
            return .sent
        } catch {
            return .denied
        }
    }

    /// Injectable authorization operation: tests never contact the system centre.
    func requestAuthorizationIfNeeded(using request: @escaping @MainActor () async -> Bool) async -> Bool {
        guard settings.wantsNotificationPermission else { return false }
        return await performAuthorizationRequest(using: request) {
            self.settings.wantsNotificationPermission
        }
    }

    /// The update notice, which is not a usage-alert switch. Asked when Notify
    /// first is left on — opening About, choosing it, or a scheduled find that
    /// has not been allowed to post yet. Show the window does not ask.
    func requestUpdateNoticeAuthorization() async -> Bool {
        guard Self.isSupported else { return false }
        return await requestUpdateNoticeAuthorization {
            await self.performAuthorizationRequest()
        }
    }

    /// Same as `requestUpdateNoticeAuthorization()`, with the centre call
    /// supplied. A false result is a refusal or a missing centre, and the
    /// caller shows Sparkle's window so the update is not lost.
    func requestUpdateNoticeAuthorization(using request: @escaping @MainActor () async -> Bool) async -> Bool {
        guard settings.updateDiscovery == .notifyFirst else { return false }
        return await performAuthorizationRequest(using: request) {
            self.settings.updateDiscovery == .notifyFirst
        }
    }

    private func performAuthorizationRequest() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
        await readAuthorization()
        return granted
    }

    /// One in-flight prompt for every caller. `stillWanted` is checked before
    /// joining and again after, so a switch that went off while the prompt was
    /// up does not count as a grant for that feature.
    private func performAuthorizationRequest(
        using request: @escaping @MainActor () async -> Bool,
        stillWanted: @escaping @MainActor () -> Bool
    ) async -> Bool {
        guard stillWanted() else { return false }
        if let authorizationRequest {
            return await authorizationRequest.value && stillWanted()
        }
        let pending = Task { await request() }
        authorizationRequest = pending
        let granted = await pending.value
        authorizationRequest = nil
        return granted && stillWanted()
    }

    /// Whether a `.stale` reading should count against this account.
    ///
    /// False for a **push route** — Claude Code's status line only writes while
    /// a session runs — and false for a reading out of an app's own saved state
    /// (`UsageRoute.appCache`). Devin's figures are written when its app
    /// launches and not again while it runs, so an old reading means nobody has
    /// relaunched it, not that a check failed. Counting that would post "the
    /// last few checks didn't get through" over a route where every check got
    /// through — the one thing these rules exist to prevent.
    ///
    /// `nonisolated static` and pure, so a test can pin the rule directly.
    nonisolated static func staleMeansFailure(
        route: UsageSource,
        raw: ProviderUsage,
        for account: AccountKey
    ) -> Bool {
        !route.reportsOnlyWhenUsed(for: account) && raw.origin != .appCache
    }

    /// A reading has landed. Decide what it is worth saying, and say it.
    ///
    /// `raw` is what the provider's service actually returned, before
    /// `UsageCache.reconciled` swapped a failure for the last good figures.
    /// The panel needs the reconciled one; the rules need both.
    func observe(_ reading: ProviderUsage, raw: ProviderUsage, as account: AccountKey) {
        // Held whatever is switched on, in memory only, so switching a
        // reminder on can judge the reading already in hand.
        if holdForReminders(reading, raw: raw, as: account) { considerReminders() }

        // Nothing switched on means no work and, more to the point, **no
        // file**: without this the memory was written on the first pass of
        // every launch — measured — and a run of failures was counted up for a
        // feature nobody had turned on. Ribbons keep the same file: they need
        // the previous fraction to know a reset happened.
        guard settings.wantsUsageAlerts || settings.celebratesReset else { return }
        // Notices wait for a grant; ribbons do not. A permission dialog in
        // flight must still not consume a warning, so the notice half stays
        // out until that returns — and takes the ribbons with it for that
        // one pass, rather than mark a reset seen and then stay silent.
        // Outage checks read status pages, not readings, so they are not here.
        if settings.wantsUsageAlerts {
            guard authorizationRequest == nil,
                  !Self.isSupported || authorization != .notDetermined else { return }
        }

        let before = memory
        let alerts = memory.alerts(
            for: reading,
            raw: raw.state,
            as: account,
            threshold: settings.alertThreshold,
            announcesReset: settings.alertsOnReset,
            announcesFailure: settings.alertsOnFailure,
            celebratesReset: settings.celebratesReset,
            celebratesHourlyReset: settings.celebratesHourlyReset,
            lowBalance: settings.lowBalanceAlert(for: account),
            staleMeansFailure: Self.staleMeansFailure(
                route: settings.source(for: account), raw: raw, for: account
            ),
            announcesExhaustion: settings.forecastsExhaustion(for: account)
                && settings.wantsExhaustionAlerts,
            exhaustionStages: settings.forecastsExhaustion(for: account) && settings.exhaustionAlerts
                ? settings.exhaustionStages : [],
            announcesBeforeReset: settings.forecastsExhaustion(for: account)
                && settings.exhaustionNotifyBeforeReset,
            // The one clock reading in here, taken at the edge and passed in,
            // so the rules themselves stay decidable from their arguments.
            now: Date()
        )

        if memory != before { save() }
        playCelebrations(from: alerts)
        // The memory is kept up to date whether or not anything can be posted:
        // a build with no bundle, or a grant that was refused, must not come
        // back later and announce a fortnight of crossings it slept through.
        guard Self.isSupported else { return }
        for alert in alerts where alert.kind != .celebration {
            post(alert)
        }
    }

    /// Hands advance reminders to the notification centre, or takes back the
    /// ones that are no longer wanted.
    ///
    /// Separate from `observe`. Those rules speak after a reading; these are
    /// scheduled before a time the provider — or Codex Resets — already named.
    /// An unbundled build returns before the book changes, so a later bundled
    /// launch can still deliver them. A grant that has not been given yet does
    /// the same: nothing is marked delivered for a notification that was not
    /// posted. Switching both reminders off still cancels whatever is pending.
    func syncAdvanceReminders(_ desired: [AdvanceReminder], posting: Bool) {
        guard Self.isSupported else { return }
        // `start` reads the grant asynchronously. A launch sync that lands in
        // that gap must not treat "not asked yet" as a refusal, or a reminder
        // that became due while Pulse was quit would wait for the next poll.
        if authorization == .notDetermined {
            advanceRetry?.cancel()
            advanceRetry = nil
            if posting {
                let desired = desired
                advanceRetry = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let self, !Task.isCancelled else { return }
                    self.advanceRetry = nil
                    guard self.authorization != .notDetermined else { return }
                    let stillPosting = self.settings.wantsAdvanceReminders
                    self.syncAdvanceReminders(stillPosting ? desired : [], posting: stillPosting)
                }
                return
            }
        }
        let allowed = !posting || authorization == .authorized || authorization == .provisional
        guard allowed else { return }

        let before = advance.memory
        let step = advance.reconcile(desired: desired, enabled: posting, now: Date())
        if advance.memory != before { saveAdvance() }

        guard !step.cancel.isEmpty || !step.schedule.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        // Adding a request with the same identifier replaces a pending one.
        // Removing it in the same turn can drop the replacement.
        let replacing = Set(step.schedule.map(\.identifier))
        let cancel = step.cancel.filter { !replacing.contains($0) }
        if !cancel.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: cancel)
        }
        for reminder in step.schedule {
            postAdvance(reminder)
        }
    }

    private func postAdvance(_ reminder: AdvanceReminder) {
        let content = UNMutableNotificationContent()
        switch reminder.kind {
        case .predicted(let when):
            content.title = .localized("Predicted reset")
            content.body = .localized("An announced Codex reset is set for \(Self.clock(when)).")
        case .regular(let account, let window, let when):
            content.title = account
            content.subtitle = window
            content.body = .localized("Resets \(Self.clock(when))")
        }
        content.sound = .default

        let trigger: UNNotificationTrigger?
        if let fire = reminder.fireAt, fire.timeIntervalSinceNow > 1 {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: fire.timeIntervalSinceNow, repeats: false)
        } else {
            trigger = nil
        }
        let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    private static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate(
            Calendar.current.isDateInToday(date) ? "jmm" : "MMMdjmm"
        )
        return formatter.string(from: date)
    }

    /// One overlay per account per pass. Two of Qoder's bars turning over
    /// together is one piece of news, named Qoder, not two shows in a row.
    private func playCelebrations(from alerts: [UsageAlert]) {
        guard settings.celebratesReset else { return }
        var seen = Set<AccountKey>()
        for alert in alerts where alert.kind == .celebration {
            guard seen.insert(alert.account).inserted else { continue }
            ResetCelebration.shared.play(name: settings.label(for: alert.account))
        }
    }

    /// Keeps the last live reading of an account whose weekly limit is
    /// reminded about (`ResetReminderRule.heldWeekly`): a failed or skipped
    /// fetch keeps the one before, within the age limit; only an answer that
    /// the account is signed out, or has no plan, drops it. True when the
    /// account is one the reminder is about.
    private func holdForReminders(_ reading: ProviderUsage, raw: ProviderUsage, as account: AccountKey) -> Bool {
        let weekly = ResetReminderRule.weeklyProviders.contains(account.provider)
        if weekly {
            weeklyReadings[account.id] = ResetReminderRule.heldWeekly(weeklyReadings[account.id], after: reading, raw: raw)
            if account == AccountKey(.codex), case .unavailable(let reason) = raw.state {
                switch reason {
                case .signInRequired, .signedOut, .notSignedIn:
                    heldCredits.record([], for: account, at: Date())
                default: break
                }
            }
        }
        let hadExpiry = expiryReadings[account.id] != nil
        if case .live = raw.state {
            expiryReadings[account.id] = raw.windows.contains { $0.nextExpiry != nil } ? raw : nil
        } else if case .unavailable(let reason) = raw.state, ResetReminderRule.dropsHeldWeekly(reason) {
            expiryReadings[account.id] = nil
        }
        return weekly || (settings.alertsBeforeUsageCreditExpiry && (hadExpiry || expiryReadings[account.id] != nil))
    }

    /// Codex's reset credits as `UsageStore.refreshCodexResetCredits` last
    /// read them. Nil — no answer, or no reset-credit block — keeps the
    /// previous answer, within the same age limit.
    func observeResetCredits(_ credits: [CodexResetCredit]?, for account: AccountKey, at readAt: Date = Date()) {
        heldCredits.reminder(isOn: settings.alertsBeforeCreditExpiry, at: readAt)
        heldCredits.record(credits, for: account, at: readAt)
        considerReminders()
    }

    /// Says what is due before a weekly reset or a credit's expiry, and sets
    /// the clock for the next stage.
    ///
    /// **Its own clock, not the refresh pass.** Refreshes come every 2 to 30
    /// minutes, so a reminder that waited for one could be half an hour late
    /// for a 1-hour mark. A sleeping task wakes at the mark and judges the
    /// reading in hand; every reading and switch change recomputes it. A
    /// scheduled `UNNotificationRequest` was the alternative and is not used:
    /// macOS delivers a missed one after the Mac wakes, past a reset it was
    /// written for, with figures read before it slept.
    func considerReminders(now: Date = Date()) {
        reminderTimer?.cancel()
        reminderTimer = nil
        let weekly = settings.alertsBeforeWeeklyReset
        let credits = settings.alertsBeforeCreditExpiry
        heldCredits.reminder(isOn: credits, at: now)
        let usageCredits = settings.alertsBeforeUsageCreditExpiry
        let escalation = settings.expiryEscalation
        if !escalation.popup || (!credits && !usageCredits) {
            expiryPopup.hide()
            popupDeadline = nil
        }
        guard weekly || credits || usageCredits else { return }
        let allowNotice = !Self.isSupported || (authorizationRequest == nil
            && (authorization == .authorized || authorization == .provisional))

        let shown = Set(settings.shownAccounts.map(\.id))
        var deadlines: [ResetDeadline] = []
        if weekly {
            deadlines += weeklyReadings
                .filter { shown.contains($0.key) }
                .compactMap { ResetReminderRule.weeklyDeadline(in: $0.value, now: now) }
        }
        if credits { deadlines += heldCredits.deadlines(shown: shown, now: now) }
        if usageCredits {
            deadlines += expiryReadings.filter { shown.contains($0.key) }.values.flatMap {
                ResetReminderRule.usageCreditDeadlines(in: $0, now: now)
            }
            deadlines += ResetReminderRule.localCreditDeadlines(settings.localCreditExpiries, now: now)
        }
        deadlines.sort { $0.key < $1.key }

        var checks: [Date] = []
        if allowNotice {
            let before = reminders
            let due = reminders.reminders(for: deadlines, now: now, resetCards: settings.resetCardExpiryLead,
                                          usageCredits: settings.usageCreditExpiryLead,
                                              resetCardHours: settings.resetCardReminderHours,
                                              usageCreditHours: settings.usageCreditReminderHours)
            if reminders != before { Self.persist(reminders, to: reminderFile) }
            if Self.isSupported { post(due, now: now) }
            if let next = reminders.nextCheck(for: deadlines, now: now, resetCards: settings.resetCardExpiryLead,
                                              usageCredits: settings.usageCreditExpiryLead,
                                              resetCardHours: settings.resetCardReminderHours,
                                              usageCreditHours: settings.usageCreditReminderHours) { checks.append(next) }
        }
        if Self.isSupported, escalation.popup || escalation.automatic {
            checks += considerExpiryEscalation(deadlines.filter(\.isExpiry), now: now, allowNotice: allowNotice)
        }
        guard let next = checks.min() else { return }
        // A second past the mark, so the check lands on the right side of it.
        let delay = next.timeIntervalSince(now) + 1
        reminderTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.considerReminders()
        }
    }

    private func loadExpiryBook() -> ExpiryEscalationBook {
        if let expiryBook { return expiryBook }
        return settings.defaults.data(forKey: Self.expiryBookKey)
            .flatMap { try? JSONDecoder().decode(ExpiryEscalationBook.self, from: $0) } ?? ExpiryEscalationBook()
    }

    @discardableResult
    private func saveExpiryBook(_ book: ExpiryEscalationBook) -> Bool {
        guard let data = try? JSONEncoder().encode(book) else { return false }
        settings.defaults.set(data, forKey: Self.expiryBookKey)
        expiryBook = book
        return true
    }

    private func considerExpiryEscalation(_ deadlines: [ResetDeadline], now: Date, allowNotice: Bool) -> [Date] {
        let rule = settings.expiryEscalation
        let sorted = deadlines.sorted { $0.at < $1.at }
        if let popupDeadline, !sorted.contains(popupDeadline) {
            expiryPopup.hide()
            self.popupDeadline = nil
        }
        var book = loadExpiryBook()
        book.prune(at: now)
        var next: [Date] = popupDeadline.map { [$0.at] } ?? []

        if rule.popup, expiryScreenReady, !redeemingExpiry, !expiryPopup.isShowing {
            let pending = sorted.filter { book.shown[$0.key] == nil }
            let due = pending.filter { rule.popupTime(expiry: $0.at, now: now) == now }
            if let first = due.first(where: { $0.redemptionID != nil }) ?? due.first {
                book.shown[first.key] = first.at
                if saveExpiryBook(book) {
                    popupDeadline = first
                    next.append(first.at)
                    let card = first.redemptionID == nil ? nil : first
                    let left = Self.timeLeft(first.at.timeIntervalSince(now))
                    let body: String = first.redemptionID != nil
                        ? .localized("A Codex reset card expires in \(left), at \(Self.clockText(first.at)).")
                        : .localized("Usage credits expire in \(left), at \(Self.clockText(first.at)).")
                    expiryPopup.show(body: body, canRedeem: card != nil, redeem: { [weak self] in
                        if let card { self?.redeemExpiry(card, automatically: false) }
                    }, didDismiss: { [weak self] in
                        self?.popupDeadline = nil
                        self?.considerReminders()
                    })
                }
            } else {
                next += pending.compactMap { rule.popupTime(expiry: $0.at, now: now) }.filter { $0 > now }
            }
        }

        if rule.automatic, allowNotice, !redeemingExpiry, redeemExpiryCard != nil,
           let first = sorted.first(where: { $0.redemptionID != nil && book.attempted[$0.key] == nil }) {
            let threshold = first.at.addingTimeInterval(-TimeInterval(rule.autoLead.rawValue) * 60)
            let cooldown = book.lastAutomaticAttempt?.addingTimeInterval(5 * 60) ?? .distantPast
            let autoAt = max(threshold, cooldown, nextAutomaticPreflight)
            if autoAt < first.at {
                if autoAt > now { next.append(autoAt) }
                else { redeemExpiry(first, automatically: true) }
            }
        }
        return next
    }

    private func redeemExpiry(_ deadline: ResetDeadline, automatically: Bool) {
        guard !redeemingExpiry, let id = deadline.redemptionID, let redeemExpiryCard else { return }
        redeemingExpiry = true
        Task { [weak self] in
            guard let self else { return }
            if automatically {
                await self.readAuthorization()
                guard self.authorization == .authorized || self.authorization == .provisional else {
                    self.redeemingExpiry = false
                    self.considerReminders()
                    return
                }
            }
            var willDispatch = false
            let result = await redeemExpiryCard(id, deadline.at) { [weak self] in
                guard let self, self.settings.isEnabled(deadline.account), deadline.at > Date() else { return false }
                if !automatically { return true }
                let now = Date()
                guard self.settings.expiryEscalation.automatic, self.settings.alertsBeforeCreditExpiry,
                      self.authorization == .authorized || self.authorization == .provisional,
                      deadline.at.timeIntervalSince(now) <= TimeInterval(self.settings.expiryEscalation.autoLead.rawValue) * 60
                else { return false }

                // The provider calls this only after confirming the exact card.
                // Record the attempt before dispatch so an ambiguous write cannot retry.
                var book = self.loadExpiryBook()
                guard book.reserve(deadline, at: now), self.saveExpiryBook(book) else { return false }
                willDispatch = true
                return true
            }
            self.redeemingExpiry = false
            if automatically, !willDispatch {
                // No request was issued. Try a new read, not a blind redemption.
                // Back off even if a refresh comes back immediately.
                self.nextAutomaticPreflight = Date().addingTimeInterval(60)
                if self.settings.expiryEscalation.automatic,
                   self.settings.alertsBeforeCreditExpiry,
                   self.settings.isEnabled(deadline.account),
                   self.authorization == .authorized || self.authorization == .provisional {
                    var book = self.loadExpiryBook()
                    if book.markPreflightNotice(deadline, at: Date()), self.saveExpiryBook(book) {
                        let content = UNMutableNotificationContent()
                        content.title = self.settings.label(for: deadline.account)
                        content.subtitle = .localized("Automatic reset card use")
                        content.body = .localized("No reset request was sent. Check Available in Codex → Settings → Usage & billing → Usage limit resets.")
                        content.sound = .default
                        self.add(UNNotificationRequest(identifier: "expiry-preflight|\(deadline.key)", content: content, trigger: nil))
                    }
                }
                self.considerReminders()
                return
            }
            if !automatically, self.expiryScreenReady {
                self.popupDeadline = nil
                self.expiryPopup.show(body: result.message, canRedeem: false, redeem: {},
                                      didDismiss: { [weak self] in self?.considerReminders() })
            } else if self.authorization == .authorized || self.authorization == .provisional {
                let content = UNMutableNotificationContent()
                content.title = self.settings.label(for: deadline.account)
                content.subtitle = automatically ? .localized("Automatic reset card use") : .localized("Limit reset credits")
                content.body = result.message
                content.sound = .default
                self.add(UNNotificationRequest(identifier: "expiry-result|\(deadline.key)", content: content, trigger: nil))
            }
            // An automatic run must not cascade through all other cards when
            // the provider declines or its outcome is unknown. A normal fresh
            // read or the next deadline supplies the next evaluation.
            if !automatically { self.considerReminders() }
        }
    }

    /// One notification per weekly limit, and one per account for the credits
    /// due at once.
    private func post(_ due: [ResetReminder], now: Date) {
        var credits: [AccountKey: [Date]] = [:]
        for reminder in due {
            let deadline = reminder.deadline
            switch deadline.subject {
            case .weeklyReset(let window):
                let content = UNMutableNotificationContent()
                content.title = settings.label(for: deadline.account)
                content.subtitle = window.name
                content.body = Self.weeklyReminderBody(window: window, at: deadline.at, now: now)
                content.sound = .default
                add(UNNotificationRequest(
                    identifier: "reset-reminder|\(deadline.account.id)|\(window.id)", content: content, trigger: nil
                ))
            case .creditExpiry:
                credits[deadline.account, default: []].append(deadline.at)
            case .usageCreditExpiry(_, let label):
                let content = UNMutableNotificationContent()
                content.title = label == nil ? "ChatGPT" : settings.label(for: deadline.account)
                content.subtitle = label ?? .localized("Usage credits")
                content.body = label == nil
                    ? .localized("Your saved credit expiry is in \(Self.timeLeft(deadline.at.timeIntervalSince(now))), at \(Self.clockText(deadline.at)).")
                    : .localized("Usage credits expire in \(Self.timeLeft(deadline.at.timeIntervalSince(now))), at \(Self.clockText(deadline.at)).")
                content.sound = .default
                add(UNNotificationRequest(identifier: deadline.key, content: content, trigger: nil))
            }
        }
        for (account, expiries) in credits {
            guard let soonest = expiries.min() else { continue }
            let content = UNMutableNotificationContent()
            content.title = settings.label(for: account)
            content.subtitle = .localized("Limit reset credits")
            content.body = Self.creditReminderBody(count: expiries.count, soonest: soonest, now: now)
            content.sound = .default
            add(UNNotificationRequest(identifier: "credit-expiry|\(account.id)", content: content, trigger: nil))
        }
    }

    private func add(_ request: UNNotificationRequest) {
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// "35% left. Resets in 1 hour, at 14:05." What is left whichever way the
    /// panel counts: what is left is the point. Static for the tests.
    nonisolated static func weeklyReminderBody(window: UsageWindow, at resets: Date, now: Date) -> String {
        .localized("\(window.percentText(remaining: true)) left. Resets in \(timeLeft(resets.timeIntervalSince(now))), at \(clockText(resets)).")
    }

    nonisolated static func creditReminderBody(count: Int, soonest: Date, now: Date) -> String {
        let left = timeLeft(soonest.timeIntervalSince(now))
        return count == 1
            ? .localized("One expires in \(left), at \(clockText(soonest)).")
            : .localized("\("\(count)") are about to expire, the first in \(left), at \(clockText(soonest)).")
    }

    /// "1 day", "1 hour", "25 minutes": whole hours from 55 minutes up, so a
    /// mark checked a few seconds late still reads as the mark.
    nonisolated static func timeLeft(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        formatter.calendar = {
            var calendar = Calendar.current
            calendar.locale = LocalizationSource.locale
            return calendar
        }()
        let minutes = max((seconds / 60).rounded(), 1)
        if minutes >= 55 {
            formatter.allowedUnits = [.day, .hour]
            return formatter.string(from: max((minutes / 60).rounded(), 1) * 3_600) ?? ""
        }
        formatter.allowedUnits = [.minute]
        return formatter.string(from: minutes * 60) ?? ""
    }

    /// Asks the status pages of the providers in use whether their service is
    /// down, and says so (`OutageMemory`). Called every `checkInterval` and
    /// when the setting is switched; one check at a time, its pages at once.
    ///
    /// **Only providers switched on**: a disabled one is not fetched, and a
    /// page that can't be read changes nothing. What is no longer watched —
    /// the switch off, a provider off — is forgotten here.
    func checkServices() {
        guard settings.alertsOnOutage else {
            forgetOutages(except: [])
            return
        }
        let pages = Array(Set(settings.shownAccounts.map(\.provider)))
            .compactMap(settings.statusPage(for:))
            .sorted { $0.id < $1.id }
        forgetOutages(except: Set(pages))
        guard outageCheck == nil, authorizationRequest == nil,
              !Self.isSupported || authorization != .notDetermined else { return }
        guard !pages.isEmpty else { return }
        // A company's page read once for every provider on it.
        let feeds = Set(pages.map(\.feed))

        outageCheck = Task {
            let read = await withTaskGroup(of: (StatusFeed, [ServiceStatus.Component]?).self) { group in
                for feed in feeds {
                    group.addTask { (feed, await ServiceStatus.current(feed)) }
                }
                var read: [StatusFeed: [ServiceStatus.Component]] = [:]
                for await (feed, components) in group { read[feed] = components }
                return read
            }
            for page in pages {
                guard let components = read[page.feed] else { continue }
                consider(components.filter(page.notifiesAbout), from: page)
            }
            outageCheck = nil
        }
    }

    private func forgetOutages(except pages: Set<StatusPage>) {
        var kept = outages
        kept.keepOnly(pages)
        guard kept != outages else { return }
        outages = kept
        Self.persist(outages, to: outageFile)
    }

    private func consider(_ components: [ServiceStatus.Component], from page: StatusPage) {
        // Switched off while the page was being read.
        guard settings.alertsOnOutage else { return }
        let before = outages
        let change = outages.changes(in: components, on: page)
        if outages != before { Self.persist(outages, to: outageFile) }
        // Kept up to date whether or not anything can be posted, for the same
        // reason the limits' memory is.
        guard Self.isSupported, !change.isEmpty else { return }

        let content = UNMutableNotificationContent()
        content.title = page.provider.displayName
        content.subtitle = .localized("Service status")
        // A status, not an event: true whenever it is read.
        let down = change.worse.isEmpty ? "" : String.localized("\(page.company) reports \(Self.list(change.worse, states: true)).")
        let back = change.recovered.isEmpty ? "" : String.localized("Back to normal: \(Self.list(change.recovered, states: false)).")
        content.body = Self.joined(down, back)
        content.sound = .default

        // One per provider: a newer word on the same service replaces the last.
        let request = UNNotificationRequest(
            identifier: "service-status-\(page.provider.rawValue)",
            content: content,
            trigger: nil
        )
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// "CLI (Partial outage) and Codex API (Degraded performance)", in the
    /// interface language's own way of listing.
    private static func list(_ components: [ServiceStatus.Component], states: Bool) -> String {
        let items = components.map { component in
            states ? String.localized("\(component.name) (\(component.state.title))") : component.name
        }
        let formatter = ListFormatter()
        formatter.locale = LocalizationSource.locale
        return formatter.string(from: items) ?? items.joined(separator: ", ")
    }

    static func windowStarterFailure(for provider: Provider, outcome: WindowStarter.Outcome, title: String) -> UNNotificationRequest? {
        let body: String
        switch outcome {
        case .sent: return nil
        case .timedOut:
            body = .localized("The tool didn't answer in time. No retry until the next reset.")
        case .failed:
            body = .localized("The message didn't go through; check that the tool is signed in. No retry until the next reset.")
        case .toolMissing:
            body = .localized("The command-line tool wasn't found. No retry until the next reset.")
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = .localized("Couldn't start the window")
        content.body = body
        content.sound = .default
        return UNNotificationRequest(identifier: "window-starter-\(provider.rawValue)", content: content, trigger: nil)
    }

    /// The attempt is already recorded in Settings. A pending permission
    /// prompt may finish after a missing tool has already returned.
    func postWindowStarterFailure(for provider: Provider, outcome: WindowStarter.Outcome) {
        guard Self.isSupported, settings.primesWindows(for: provider),
              let request = Self.windowStarterFailure(for: provider, outcome: outcome, title: settings.label(for: AccountKey(provider)))
        else { return }
        Task {
            if let authorizationRequest {
                guard await authorizationRequest.value else { return }
            }
            guard settings.primesWindows(for: provider) else { return }
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    private func post(_ alert: UsageAlert) {
        let content = UNMutableNotificationContent()
        content.title = settings.label(for: alert.account)
        if let subtitle = subtitle(for: alert) { content.subtitle = subtitle }
        content.body = body(for: alert)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: alert.identifier,
            content: content,
            // Now, not on a schedule.
            trigger: nil
        )
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// The limit's own name, which is the second thing you need after knowing
    /// which account it is. An account-wide fault has no limit to name.
    private func subtitle(for alert: UsageAlert) -> String? {
        if case .unreadable = alert.kind { return .localized("Can't be read") }
        if case .lowBalance = alert.kind { return .localized("Balance") }
        return alert.window?.name
    }

    private func body(for alert: UsageAlert) -> String {
        switch alert.kind {
        case .unreadable(let reason):
            // The unavailable copy is already a localized sentence that says
            // what to do about it — which is exactly what this notification is
            // for. Nothing is gained by writing it a second time here.
            return reason?.message
                ?? .localized("The last few checks didn't get through, so the panel is showing older figures.")

        case .approaching:
            guard let window = alert.window else { return "" }
            let figure = window.percentText(remaining: settings.showsRemaining)
            let said: String = settings.showsRemaining
                ? .localized("\(figure) left.")
                : .localized("\(figure) used.")
            return Self.joined(said, Self.resetSentence(alert.window))

        case .lowBalance(let remaining):
            // The figure and nothing else. There is no window to say when it
            // comes back, because it does not come back on its own — this
            // provider's credit is bought, and the only thing that refills it
            // is the reader.
            return .localized("\(remaining) left.")

        case .spent:
            return Self.joined(.localized("This limit is spent."), Self.resetSentence(alert.window))

        case .reset, .celebration:
            return .localized("This limit has reset.")

        case .exhaustion(_, let remaining):
            let when = BurnRate.approximate(remaining)
            return .localized("May run out in \(when).")

        case .exhaustionBeforeReset(let remaining):
            let when = BurnRate.span(remaining)
            return .localized("At the current pace, about \(when) before the next reset.")
        }
    }

    /// When it comes back, when the provider says.
    ///
    /// Nothing at all when it doesn't. A window's `windowSeconds` is sometimes
    /// only a sort key — see `UsageWindow.reportsLength` — so the fallback the
    /// card can use ("a 7-day limit") is not available here without printing a
    /// length nobody reported.
    private static func resetSentence(_ window: UsageWindow?) -> String {
        guard let resets = window?.resetsAt else { return "" }
        return String.localized("Resets \(clockText(resets))")
    }

    /// The time alone today, the date and time otherwise.
    nonisolated private static func clockText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate(
            Calendar.current.isDateInToday(date) ? "jmm" : "MMMdjmm"
        )
        return formatter.string(from: date)
    }

    /// Two sentences, with a space only where one is wanted. A Chinese full
    /// stop is full-width and carries its own trailing space; adding another
    /// leaves a visible gap mid-line. Same rule as `appearanceSubtitle`.
    private static func joined(_ first: String, _ second: String) -> String {
        guard !second.isEmpty else { return first }
        guard !first.isEmpty else { return second }
        return first.hasSuffix("。") ? first + second : first + " " + second
    }

    private func readAuthorization() async {
        authorization = await UNUserNotificationCenter.current()
            .notificationSettings()
            .authorizationStatus
        onAuthorizationChange?(authorization)
    }

    /// The click handler, installed at launch even when monitoring has not
    /// started yet, so an update notice can open the offer before a provider
    /// has been chosen. A second call leaves the first handler in place.
    func installTapHandler(
        openSettings: @escaping @MainActor () -> Void,
        openRecap: @escaping @MainActor (Recap.Period) -> Void = { _ in },
        openUpdate: @escaping @MainActor () -> Void = {},
        openInstalledUpdate: @escaping @MainActor (_ version: String?, _ notes: String?) -> Void = { _, _ in }
    ) {
        guard Self.isSupported, tapHandler == nil else { return }
        let handler = NotificationTapHandler(
            open: openSettings,
            openRecap: openRecap,
            openUpdate: openUpdate,
            openInstalledUpdate: openInstalledUpdate
        )
        tapHandler = handler
        UNUserNotificationCenter.current().delegate = handler
    }

    /// One serial queue, so two saves cannot land out of order and neither
    /// lands on the main thread.
    ///
    /// `observe` runs from `UsageStore.commit` for every account of every
    /// pass, and the memory changes whenever a figure moves — so this was an
    /// encode plus an atomic write (temp file, rename) on the UI thread
    /// several times a refresh. Small file, wrong thread.
    private static let disk = DispatchQueue(label: "Pulse.alerts", qos: .utility)

    private func saveAdvance() {
        let snapshot = advance.memory
        let destination = advanceFile
        Self.disk.async {
            PulseStorage.prepare()
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: destination, options: .atomic)
        }
    }

    private func save() {
        Self.persist(memory, to: memoryFile)
    }

    /// Snapshot on the actor, write off it: both memories are value types, so
    /// the queue gets bytes nobody else can be changing underneath it. The
    /// path is passed in too — the files are main-actor isolated with the rest
    /// of this type, and reading one from the queue is the kind of
    /// actor-isolation slip that is a warning here and an error in Xcode.
    private static func persist<Value: Encodable & Sendable>(_ snapshot: Value, to destination: URL) {
        disk.async {
            PulseStorage.prepare()
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: destination, options: .atomic)
        }
    }
}

/// Opens Settings when a notification is clicked — and the recap window when
/// it is the recap's.
///
/// Every one of the others is about an account, and everything you can do about
/// any of them — change a route, sign in again, paste a key, switch the provider
/// off — is in that window. It opens on whichever pane was last shown rather
/// than the account's own: the pane is the view's own state, and reaching into
/// it from here would mean threading a selection through the window controller
/// for a feature that is one click away as it is.
///
/// The recap's identifier carries its month (`RecapNoticeRule`), so a click
/// opens the recap on that month. The update notice (`blinky-update`) opens
/// the offer Sparkle is holding; dismissing that one does nothing, because
/// the window was not asked for. The notice after a silent install
/// (`blinky-update-installed`) opens that release's notes, and dismissing it
/// does nothing for the same reason.
final class NotificationTapHandler: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    enum Destination: Equatable {
        case settings
        case recap(Recap.Period)
        case update
        case installedUpdate
    }

    private let open: @MainActor () -> Void
    private let openRecap: @MainActor (Recap.Period) -> Void
    private let openUpdate: @MainActor () -> Void
    private let openInstalledUpdate: @MainActor (String?, String?) -> Void

    init(
        open: @escaping @MainActor () -> Void,
        openRecap: @escaping @MainActor (Recap.Period) -> Void = { _ in },
        openUpdate: @escaping @MainActor () -> Void = {},
        openInstalledUpdate: @escaping @MainActor (String?, String?) -> Void = { _, _ in }
    ) {
        self.open = open
        self.openRecap = openRecap
        self.openUpdate = openUpdate
        self.openInstalledUpdate = openInstalledUpdate
    }

    /// Where a click goes. A dismissed update notice is `nil`: the offer stays
    /// held, and a dismissed "just installed" notice stays dismissed. Every
    /// other notice still opens Settings, including a dismissal, which is the
    /// behaviour those notices already had.
    static func destination(for identifier: String, actionIdentifier: String = UNNotificationDefaultActionIdentifier) -> Destination? {
        if identifier == UpdateAnnouncement.notificationIdentifier {
            guard actionIdentifier == UNNotificationDefaultActionIdentifier else { return nil }
            return .update
        }
        if identifier == InstalledUpdateNotice.notificationIdentifier {
            guard actionIdentifier == UNNotificationDefaultActionIdentifier else { return nil }
            return .installedUpdate
        }
        if let period = RecapNoticeRule.period(fromIdentifier: identifier) {
            return .recap(period)
        }
        return .settings
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// The completion-handler form rather than the `async` one, deliberately.
    /// These are *optional* protocol requirements, so a signature that doesn't
    /// match the selector isn't an error — it is a method that is simply never
    /// called, and a click that does nothing looks exactly like a click that
    /// was never wired up. This spelling is the one the header declares.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let open = open
        let openRecap = openRecap
        let openUpdate = openUpdate
        let openInstalledUpdate = openInstalledUpdate
        let destination = Self.destination(
            for: response.notification.request.identifier,
            actionIdentifier: response.actionIdentifier
        )
        let userInfo = response.notification.request.content.userInfo
        let installedVersion = userInfo[InstalledUpdateNotice.versionUserInfoKey] as? String
        let installedNotes = userInfo[InstalledUpdateNotice.notesUserInfoKey] as? String
        let finish = UncheckedBox(completionHandler)
        Task { @MainActor in
            switch destination {
            case .settings: open()
            case .recap(let period): openRecap(period)
            case .update: openUpdate()
            case .installedUpdate: openInstalledUpdate(installedVersion, installedNotes)
            case nil: break
            }
            finish.value()
        }
    }
}


/// Carries a completion handler across to the main actor.
///
/// AppKit hands these out without a `@Sendable` on them, and the alternative —
/// calling it on whichever thread the notification centre used — is worse than
/// vouching for a closure whose whole job is to be called exactly once.
private struct UncheckedBox<T>: @unchecked Sendable {
    let value: T

    init(_ value: T) { self.value = value }
}
