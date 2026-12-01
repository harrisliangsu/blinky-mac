import Foundation
import SwiftUI
import Testing
@testable import Pulse

/// The colour language each scheme speaks, and that 1.2.1's spent-only
/// picker migrates onto it.
///
/// Red alert is green and red only — no amber step. Gradient never emits
/// alarm red. Quiet keeps the same green band as Red alert and greys only
/// the alarm / spent band — never a full-rail grey wash, and never red,
/// which is the failure 1.2.2 Quiet had after 1.2.1 left 98% used on the
/// old ladder.
///
/// On the main actor: resolving a colour backed by an `NSColor` provider makes
/// SwiftUI sync onto the main thread, and two tests doing that at once from the
/// cooperative pool deadlocked the whole run (sampled on 2026-10-09: both
/// threads in `Update.syncMain`, the main thread idle in its run loop).
@Suite("Usage tint")
@MainActor
struct UsageTintTests {
    private static func colour(
        _ used: Double,
        warningAt: WarningThreshold = .seventyFive,
        spent: Bool = false,
        scheme: RingColourScheme = .redAlert
    ) -> Color {
        UsageTint.color(
            for: used,
            isSpent: spent,
            warningAt: warningAt.fraction,
            scheme: scheme
        )
    }

    private static let usages: [Double] = [
        0, 0.2, 0.49, 0.5, 0.61, 0.74, 0.75, 0.8, 0.86, 0.98, 1
    ]

    // MARK: Red alert

    @Test("Red alert is green below the threshold and red at or above it")
    func redAlertGreenThenRed() {
        #expect(Self.colour(0.74, warningAt: .seventyFive) == .pulseGood)
        #expect(Self.colour(0.75, warningAt: .seventyFive) == .pulseWarning)
        #expect(Self.colour(0.76, warningAt: .eighty) == .pulseGood)
        #expect(Self.colour(0.61, warningAt: .sixty) == .pulseWarning)
        #expect(Self.colour(0.98) == .pulseWarning)
    }

    @Test("Red alert has no amber step")
    func redAlertHasNoAmber() {
        for threshold in WarningThreshold.allCases {
            #expect(Self.colour(0.49, warningAt: threshold) == .pulseGood)
            #expect(Self.colour(0.5, warningAt: threshold) == .pulseGood)
            #expect(Self.colour(threshold.fraction.nextDown, warningAt: threshold) == .pulseGood)
            #expect(Self.colour(threshold.fraction.nextDown, warningAt: threshold) != .pulseCaution)
            #expect(Self.colour(threshold.fraction, warningAt: threshold) == .pulseWarning)
        }
    }

    @Test("Red alert colours a spent limit deep red, wherever the threshold sits")
    func redAlertSpentIsDeepRed() {
        #expect(Self.colour(0.1, warningAt: .ninety, spent: true) == .pulseExhausted)
        #expect(Self.colour(1, warningAt: .ninety, spent: true) == .pulseExhausted)
        #expect(Self.colour(1, warningAt: .ninety) == .pulseWarning)
    }

    // MARK: Gradient

    @Test("Gradient climbs green to amber to orange, never red")
    func gradientNeverRed() {
        #expect(Self.colour(0.2, scheme: .gradient) == .pulseGood)
        #expect(Self.colour(0.5, scheme: .gradient) == .pulseCaution)
        #expect(Self.colour(0.74, warningAt: .seventyFive, scheme: .gradient) == .pulseCaution)
        #expect(Self.colour(0.75, warningAt: .seventyFive, scheme: .gradient) == .pulseGradientPeak)
        #expect(Self.colour(0.98, scheme: .gradient) == .pulseGradientPeak)
        #expect(Self.colour(1, scheme: .gradient) == .pulseGradientPeak)
        #expect(Self.colour(0.1, spent: true, scheme: .gradient) == .pulseGradientPeak)

        for used in Self.usages {
            #expect(!Self.colour(used, scheme: .gradient).isPulseAlarmRed)
            #expect(!Self.colour(used, spent: true, scheme: .gradient).isPulseAlarmRed)
        }
        for threshold in WarningThreshold.allCases {
            #expect(!Self.colour(1, warningAt: threshold, scheme: .gradient).isPulseAlarmRed)
        }
    }

    // MARK: Quiet

    @Test("Quiet keeps green below the threshold")
    func quietHealthyStaysGreen() {
        #expect(Self.colour(0.07, scheme: .quiet) == .pulseGood)
        #expect(Self.colour(0.2, scheme: .quiet) == .pulseGood)
        #expect(Self.colour(0.5, scheme: .quiet) == .pulseGood)
        #expect(Self.colour(0.74, warningAt: .seventyFive, scheme: .quiet) == .pulseGood)
        #expect(Self.colour(0.61, warningAt: .ninety, scheme: .quiet) == .pulseGood)
        // 93% remaining is 7% used — the screenshot's healthy Cursor ring.
        #expect(Self.colour(1 - 0.93, scheme: .quiet) == .pulseGood)
    }

    @Test("Quiet greys the alarm band and spent, and never red")
    func quietAlarmAndSpentAreGreyNotRed() {
        #expect(Self.colour(0.75, warningAt: .seventyFive, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(0.61, warningAt: .sixty, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(0.98, scheme: .quiet) == .pulseQuiet)
        // 2% remaining is 98% used — the screenshot's Codex ring.
        #expect(Self.colour(1 - 0.02, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(1, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(1, spent: true, scheme: .quiet) == .pulseQuietDeep)
        #expect(Self.colour(0.1, warningAt: .ninety, spent: true, scheme: .quiet) == .pulseQuietDeep)

        for used in Self.usages {
            let colour = Self.colour(used, scheme: .quiet)
            #expect(!colour.isPulseAlarmRed)
            #expect(colour != .pulseCaution)
            #expect(!Self.colour(used, spent: true, scheme: .quiet).isPulseAlarmRed)
            #expect(Self.colour(used, spent: true, scheme: .quiet) == .pulseQuietDeep)
        }
        for threshold in WarningThreshold.allCases {
            #expect(Self.colour(threshold.fraction.nextDown, warningAt: threshold, scheme: .quiet) == .pulseGood)
            #expect(Self.colour(threshold.fraction, warningAt: threshold, scheme: .quiet) == .pulseQuiet)
            #expect(!Self.colour(1, warningAt: threshold, scheme: .quiet).isPulseAlarmRed)
        }
    }

    @Test("Quiet uses the same threshold Red alert does")
    func quietUsesTheThreshold() {
        #expect(Self.colour(0.74, warningAt: .seventyFive, scheme: .quiet) == .pulseGood)
        #expect(Self.colour(0.75, warningAt: .seventyFive, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(0.8, warningAt: .sixty, scheme: .quiet) == .pulseQuiet)
        #expect(Self.colour(0.8, warningAt: .ninety, scheme: .quiet) == .pulseGood)
    }

    // MARK: Shared

    @Test("every offered figure sits above the caution step")
    func optionsClearCaution() {
        for threshold in WarningThreshold.allCases {
            #expect(threshold.fraction > UsageTint.cautionThreshold)
        }
    }

    /// The colour takes the window's verdict and does not work it out again
    /// from the fraction: 100% that the provider calls usable is the warning
    /// colour, and 100% from a provider that says nothing is still spent.
    @Test("a full limit the provider calls usable is the warning colour, not spent")
    func fullButUsable() {
        var usable = UsageWindow(id: "limit", kind: .spend, scope: nil, usedFraction: 1,
                                 windowSeconds: 86_400, resetsAt: nil)
        #expect(usable.tint(warningAt: 0.9, scheme: .redAlert) == .pulseExhausted)
        usable.reportsExhaustion = true
        #expect(usable.tint(warningAt: 0.9, scheme: .redAlert) == .pulseWarning)
        #expect(!usable.tint(warningAt: 0.9, scheme: .quiet).isPulseAlarmRed)
        usable.isExhausted = true
        #expect(usable.tint(warningAt: 0.9, scheme: .redAlert) == .pulseExhausted)
        #expect(usable.tint(warningAt: 0.9, scheme: .gradient) == .pulseGradientPeak)
    }

    @Test("the shipped defaults are Red alert at 75%")
    func defaultsAreRedAlert() {
        #expect(UsageTint.warningThreshold == 0.75)
        #expect(WarningThreshold.default == .seventyFive)
        #expect(RingColourScheme.default == .redAlert)
        #expect(AppSettings().ringColourScheme == .redAlert)
    }

    @Test("a chosen tint yields to Red alert spent red, and not to Gradient or Quiet")
    func chosenTintAndScheme() {
        let blue = Color(red: 0.25, green: 0.60, blue: 1.00)

        #expect(
            UsageTint.resolved(
                usedFraction: 0.1,
                isSpent: true,
                warningAt: 0.75,
                scheme: .redAlert,
                chosenTint: blue
            ) == .pulseExhausted
        )
        #expect(
            UsageTint.resolved(
                usedFraction: 0.98,
                isSpent: false,
                warningAt: 0.75,
                scheme: .redAlert,
                chosenTint: blue
            ) == blue
        )
        #expect(
            UsageTint.resolved(
                usedFraction: 1,
                isSpent: true,
                warningAt: 0.75,
                scheme: .gradient,
                chosenTint: blue
            ) == blue
        )
        #expect(
            UsageTint.resolved(
                usedFraction: 1,
                isSpent: true,
                warningAt: 0.75,
                scheme: .quiet,
                chosenTint: blue
            ) == blue
        )
        #expect(
            !UsageTint.resolved(
                usedFraction: 1,
                isSpent: true,
                warningAt: 0.75,
                scheme: .gradient,
                chosenTint: nil
            ).isPulseAlarmRed
        )
    }

    // MARK: Migration

    @Test("1.2.1 spent-colour values land on the matching scheme")
    func spentColourMigrates() {
        #expect(RingColourScheme.migrating(fromSpentRingColour: nil) == .redAlert)
        #expect(RingColourScheme.migrating(fromSpentRingColour: "emphasize") == .redAlert)
        #expect(RingColourScheme.migrating(fromSpentRingColour: "followUsage") == .gradient)
        #expect(RingColourScheme.migrating(fromSpentRingColour: "quiet") == .quiet)
        #expect(RingColourScheme.migrating(fromSpentRingColour: "unknown") == .redAlert)
    }

    @Test("a stored 1.2.1 Quiet value restores as Quiet and writes the new key")
    func storedQuietMigrates() {
        withIsolatedDefaults { defaults in
            defaults.set("quiet", forKey: AppSettings.spentRingColourDefaultsKey)
            #expect(AppSettings.storedRingColourScheme(in: defaults) == .quiet)
            #expect(defaults.string(forKey: AppSettings.ringColourSchemeDefaultsKey) == "quiet")
        }
    }

    @Test("a stored 1.2.1 Follow usage value restores as Gradient")
    func storedFollowUsageMigrates() {
        withIsolatedDefaults { defaults in
            defaults.set("followUsage", forKey: AppSettings.spentRingColourDefaultsKey)
            #expect(AppSettings.storedRingColourScheme(in: defaults) == .gradient)
        }
    }

    @Test("a stored 1.2.1 Emphasize value restores as Red alert and keeps the threshold")
    func storedEmphasizeMigrates() {
        withIsolatedDefaults { defaults in
            defaults.set("emphasize", forKey: AppSettings.spentRingColourDefaultsKey)
            defaults.set(WarningThreshold.sixty.rawValue, forKey: "settings.warningThreshold")
            #expect(AppSettings.storedRingColourScheme(in: defaults) == .redAlert)
            #expect(
                (defaults.object(forKey: "settings.warningThreshold") as? Int)
                    .flatMap(WarningThreshold.init(rawValue:)) == .sixty
            )
        }
    }

    @Test("the new key wins over a leftover 1.2.1 value")
    func newKeyWins() {
        withIsolatedDefaults { defaults in
            defaults.set("quiet", forKey: AppSettings.spentRingColourDefaultsKey)
            AppSettings.storeRingColourScheme(.gradient, in: defaults)
            #expect(AppSettings.storedRingColourScheme(in: defaults) == .gradient)
        }
    }

    @Test("nothing stored is Red alert and does not write a default")
    func absentStaysDefault() {
        withIsolatedDefaults { defaults in
            #expect(AppSettings.storedRingColourScheme(in: defaults) == .redAlert)
            #expect(defaults.object(forKey: AppSettings.ringColourSchemeDefaultsKey) == nil)
        }
    }

    /// A `UserDefaults` domain owned by one test, emptied on the way out.
    private func withIsolatedDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "PulseTests.ringColourScheme.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    // MARK: Light panel (#74)

    private static func resolved(_ colour: Color, _ scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return colour.resolve(in: environment)
    }

    private static func luminance(_ colour: Color.Resolved) -> Double {
        func linear(_ value: Float) -> Double {
            let value = Double(value)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour.red) + 0.7152 * linear(colour.green) + 0.0722 * linear(colour.blue)
    }

    @Test("the panel's own scheme picks the twin, not the system's")
    func usageColoursFollowTheScheme() {
        for colour in [Color.pulseGood, .pulseCaution, .pulseWarning, .pulseExhausted, .pulseGradientPeak, .pulseQuiet, .pulseQuietDeep] {
            #expect(Self.resolved(colour, .light) != Self.resolved(colour, .dark))
        }
        let good = Self.resolved(.pulseGood, .dark)
        #expect(abs(good.red - 0) < 0.01 && abs(good.green - 0.90) < 0.01 && abs(good.blue - 0.55) < 0.01)
    }

    @Test("every usage colour reads on the light surface")
    func lightTwinsHaveContrast() {
        let surface = Self.luminance(Self.resolved(PanelLight.fill, .light))
        for colour in [Color.pulseGood, .pulseCaution, .pulseWarning, .pulseExhausted, .pulseGradientPeak, .pulseQuiet, .pulseQuietDeep] {
            let ratio = (surface + 0.05) / (Self.luminance(Self.resolved(colour, .light)) + 0.05)
            #expect(ratio >= 3, "\(colour) is \(ratio):1 on the light panel")
        }
    }
}
