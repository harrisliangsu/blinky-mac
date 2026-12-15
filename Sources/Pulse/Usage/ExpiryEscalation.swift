// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import AppKit
import SwiftUI

struct ExpiryEscalationSettings: Codable, Equatable, Sendable {
    var popup = false
    var startHour = 9
    var endHour = 18
    var popupLead: ExpiryLead = .oneHour
    var automatic = false
    var autoLead: AutoResetLead = .tenMinutes

    func popupTime(expiry: Date, now: Date, calendar: Calendar = .current) -> Date? {
        guard popup, (0..<24).contains(startHour), (1...24).contains(endHour),
              startHour < endHour else { return nil }
        let threshold = max(now, expiry.addingTimeInterval(-(popupLead.stages.min() ?? 3_600)))
        guard threshold < expiry else { return nil }
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: threshold)),
                  (2...6).contains(calendar.component(.weekday, from: day)),
                  let start = calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: day),
                  let end = endHour == 24
                    ? calendar.date(byAdding: .day, value: 1, to: day)
                    : calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: day)
            else { continue }
            let candidate = max(threshold, start)
            if candidate < end, candidate < expiry { return candidate }
        }
        return nil
    }
}

enum AutoResetLead: Int, CaseIterable, Identifiable, Codable, Sendable {
    case tenMinutes = 10
    case thirtyMinutes = 30
    case oneHour = 60

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .tenMinutes: .localized("10 minutes")
        case .thirtyMinutes: .localized("30 minutes")
        case .oneHour: .localized("1 hour")
        }
    }
}

struct ExpiryEscalationBook: Codable {
    var shown: [String: Date] = [:]
    var attempted: [String: Date] = [:]
    var lastAutomaticAttempt: Date?
    private(set) var preflightNotices: [String: Date]?

    mutating func prune(at now: Date) {
        // Keep a short tail even if the provider briefly changes a deadline.
        let cutoff = now.addingTimeInterval(-7 * 86_400)
        shown = shown.filter { $0.value > cutoff }
        attempted = attempted.filter { $0.value > cutoff }
        preflightNotices = preflightNotices?.filter { $0.value > cutoff }
    }

    mutating func markPreflightNotice(_ deadline: ResetDeadline, at now: Date) -> Bool {
        guard deadline.at > now, deadline.redemptionID != nil, attempted[deadline.key] == nil,
              preflightNotices?[deadline.key] == nil else { return false }
        var notices = preflightNotices ?? [:]
        notices[deadline.key] = deadline.at
        preflightNotices = notices
        return true
    }

    /// Reserve a specific card before any write. A timeout must not trigger
    /// a second request or fall back to a different card.
    mutating func reserve(_ deadline: ResetDeadline, at now: Date) -> Bool {
        guard deadline.at > now, deadline.redemptionID != nil, attempted[deadline.key] == nil else { return false }
        attempted[deadline.key] = deadline.at
        lastAutomaticAttempt = now
        return true
    }
}

extension ResetDeadline {
    var redemptionID: String? {
        guard account == AccountKey(.codex), case .creditExpiry(let id) = subject else { return nil }
        return id
    }

    var isExpiry: Bool {
        if case .weeklyReset = subject { return false }
        return true
    }
}

/// A closeable foreground window, not a system-modal dialog. Dismiss once,
/// without keeping the user's keyboard or blocking a different application.
@MainActor
final class ExpiryPopup {
    private var window: NSPanel?
    var isShowing: Bool { window?.isVisible == true }

    func hide() {
        window?.orderOut(nil)
    }

    func show(
        body: String,
        canRedeem: Bool,
        redeem: @escaping @MainActor () -> Void,
        didDismiss: @escaping @MainActor () -> Void
    ) {
        let panel = window ?? NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 154),
            styleMask: [.titled, .utilityWindow],
            backing: .buffered, defer: false
        )
        window = panel
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.title = String.localized("Expiry reminder")
        panel.contentViewController = NSHostingController(rootView: ExpiryPopupContents(
            message: body,
            canRedeem: canRedeem,
            use: { [weak self] in self?.hide(); redeem(); didDismiss() },
            dismiss: { [weak self] in self?.hide(); didDismiss() }
        ))
        panel.center()
        panel.collectionBehavior = [.moveToActiveSpace]
        MainWindowActivation.orderFront(panel)
        MainWindowActivation.claimFrontmostApplication()
    }
}

private struct ExpiryPopupContents: View {
    let message: String
    let canRedeem: Bool
    let use: @MainActor () -> Void
    let dismiss: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: message)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(action: dismiss) { Text(localized: "Dismiss") }
                    .keyboardShortcut(.cancelAction)
                if canRedeem {
                    Button(action: use) { Text(localized: "Use reset card") }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 390)
    }
}
