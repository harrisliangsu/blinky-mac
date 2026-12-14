// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import SwiftUI

struct ExpiryNotificationsGroup: View {
    let store: UsageStore
    let settings: AppSettings
    let alerts: UsageAlerts

    @State private var showsDates = false
    @State private var draft: [LocalCreditExpiry] = []

    var body: some View {
        SettingsRow(
            String.localized("Before a limit reset credit expires"),
            subtitle: String.localized("Remind me before an unused reset card expires."),
            symbol: "arrow.counterclockwise.circle"
        ) {
            Toggle("", isOn: Binding(
                get: { settings.alertsBeforeCreditExpiry },
                set: { enabled in
                    settings.alertsBeforeCreditExpiry = enabled
                    // Reset the freshness boundary immediately, including when off.
                    alerts.considerReminders()
                    Task {
                        if enabled { _ = await alerts.requestAuthorizationIfNeeded() }
                        store.refreshCodexResetCredits()
                        alerts.considerReminders()
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(!UsageAlerts.isSupported)
        }

        if settings.alertsBeforeCreditExpiry {
            SettingsRowDivider()
            leadRow(selection: Binding(
                get: { settings.resetCardExpiryLead },
                set: {
                    settings.resetCardExpiryLead = $0
                    alerts.considerReminders()
                }
            ), options: ExpiryLead.allCases)
        }

        SettingsRowDivider()

        SettingsRow(
            String.localized("Before usage credits expire"),
            subtitle: String.localized("Uses reported expiry dates and any ChatGPT dates you add."),
            symbol: "calendar.badge.clock"
        ) {
            Toggle("", isOn: Binding(
                get: { settings.alertsBeforeUsageCreditExpiry },
                set: { enabled in
                    settings.alertsBeforeUsageCreditExpiry = enabled
                    if enabled {
                        Task {
                            _ = await alerts.requestAuthorizationIfNeeded()
                            alerts.considerReminders()
                        }
                    } else {
                        alerts.considerReminders()
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(!UsageAlerts.isSupported)
        }

        if settings.alertsBeforeUsageCreditExpiry {
            SettingsRowDivider()
            leadRow(selection: Binding(
                get: { settings.usageCreditExpiryLead },
                set: {
                    settings.usageCreditExpiryLead = $0
                    alerts.considerReminders()
                }
            ), options: ExpiryLead.allCases.filter { $0 != .legacy })

            SettingsRowDivider()
            SettingsRow(
                String.localized("ChatGPT credit expiry dates"),
                subtitle: String.localized("Enter a date for each credit batch. Remove it once those credits are used."),
                symbol: "calendar",
                nested: true
            ) {
                Button {
                    draft = settings.localCreditExpiries
                    showsDates = true
                } label: {
                    Text(localized: "Edit dates")
                }
                .popover(isPresented: $showsDates, arrowEdge: .trailing) { dateEditor }
            }
        }
    }

    private func leadRow(selection: Binding<ExpiryLead>, options: [ExpiryLead]) -> some View {
        SettingsRow(String.localized("How early"), symbol: "hourglass", nested: true) {
            Picker("", selection: selection) {
                ForEach(options) { lead in
                    Text(verbatim: lead.title).tag(lead)
                }
            }
            .labelsHidden()
            .accessibilityLabel(String.localized("How early"))
            .frame(maxWidth: SettingsLayout.controlWidth, alignment: .trailing)
        }
    }

    private var dateEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized: "ChatGPT credit expiry dates").font(.headline)
            if !draft.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach($draft) { $entry in
                            HStack {
                                DatePicker(selection: $entry.expiresAt, displayedComponents: [.date, .hourAndMinute]) {
                                    Text(localized: "Expiry date")
                                }
                                .labelsHidden()
                                .accessibilityLabel(String.localized("Expiry date"))
                                Button {
                                    draft.removeAll { $0.id == entry.id }
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .accessibilityLabel(String.localized("Remove date"))
                            }
                        }
                    }
                }
                .frame(height: min(CGFloat(draft.count) * 34, 170))
            }
            HStack {
                Button {
                    draft.append(LocalCreditExpiry(expiresAt: Date().addingTimeInterval(86_400)))
                } label: {
                    Text(localized: "Add date")
                }
                Spacer()
                Button {
                    showsDates = false
                } label: {
                    Text(localized: "Cancel")
                }
                Button {
                    settings.localCreditExpiries = draft.sorted { $0.expiresAt < $1.expiresAt }
                    alerts.considerReminders()
                    showsDates = false
                } label: {
                    Text(localized: "Save")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 365)
    }
}

extension ExpiryLead {
    var title: String {
        switch self {
        case .legacy: .localized("1 day and 1 hour")
        case .oneHour: .localized("1 hour")
        case .twelveHours: .localized("12 hours")
        case .oneDay: .localized("1 day")
        case .threeDays: .localized("3 days")
        case .oneWeek: .localized("7 days")
        case .twoWeeks: .localized("14 days")
        case .thirtyDays: .localized("30 days")
        }
    }
}

struct ExpiryEscalationControls: View {
    let settings: AppSettings
    let alerts: UsageAlerts
    @State private var confirmAutomatic = false

    var body: some View {
        SettingsGroup(String.localized("Urgent expiry reminders")) {
            SettingsRow(
                String.localized("Bring a reminder to the front"),
                subtitle: String.localized("Only on weekdays during the hours below."),
                symbol: "macwindow"
            ) {
                Toggle("", isOn: binding(\.popup))
                    .labelsHidden().toggleStyle(.switch)
                    .disabled(!UsageAlerts.isSupported)
            }
            if settings.expiryEscalation.popup {
                SettingsRowDivider()
                SettingsRow(String.localized("Working hours"), symbol: "clock", nested: true) {
                    HStack {
                        hourPicker(start: true)
                        Text(verbatim: "–")
                        hourPicker(start: false)
                    }
                }
                SettingsRowDivider()
                SettingsRow(String.localized("How early"), symbol: "hourglass", nested: true) {
                    Picker("", selection: binding(\.popupLead)) {
                        ForEach([ExpiryLead.oneHour, .twelveHours, .oneDay]) { lead in
                            Text(verbatim: lead.title).tag(lead)
                        }
                    }.labelsHidden().accessibilityLabel(String.localized("How early"))
                }
            }

            SettingsRowDivider()
            SettingsRow(
                String.localized("Automatically use a Codex reset card"),
                subtitle: String.localized("Only an available, expiring card. Never buys a reset or spends usage credits."),
                symbol: "arrow.counterclockwise"
            ) {
                Toggle("", isOn: Binding(
                    get: { settings.expiryEscalation.automatic },
                    set: { enabled in
                        if enabled { confirmAutomatic = true }
                        else { binding(\.automatic).wrappedValue = false }
                    }
                ))
                .labelsHidden().toggleStyle(.switch)
                .disabled(!UsageAlerts.isSupported || (!settings.alertsBeforeCreditExpiry && !settings.expiryEscalation.automatic))
                .confirmationDialog(
                    String.localized("Allow automatic use of expiring reset cards?"),
                    isPresented: $confirmAutomatic,
                    titleVisibility: .visible
                ) {
                    Button(String.localized("Enable")) {
                        settings.expiryEscalation.automatic = true
                        Task {
                            _ = await alerts.requestAuthorizationIfNeeded()
                            alerts.considerReminders()
                        }
                    }
                    Button(String.localized("Cancel"), role: .cancel) {}
                } message: {
                    Text(localized: "This can run outside working hours while Blinky is open. Using a card cannot be undone.")
                }
            }
            if settings.expiryEscalation.automatic {
                SettingsRowDivider()
                SettingsRow(String.localized("How early"), symbol: "hourglass", nested: true) {
                    Picker("", selection: binding(\.autoLead)) {
                        ForEach(AutoResetLead.allCases) { lead in
                            Text(verbatim: lead.title).tag(lead)
                        }
                    }.labelsHidden().accessibilityLabel(String.localized("How early"))
                }
            }
        }
    }

    private func binding<Value>(_ path: WritableKeyPath<ExpiryEscalationSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings.expiryEscalation[keyPath: path] },
            set: {
                settings.expiryEscalation[keyPath: path] = $0
                alerts.considerReminders()
            }
        )
    }

    private func hourPicker(start: Bool) -> some View {
        let rule = settings.expiryEscalation
        let hours = start ? 0...max(0, rule.endHour - 1) : min(24, rule.startHour + 1)...24
        return Picker("", selection: start ? binding(\.startHour) : binding(\.endHour)) {
            ForEach(hours, id: \.self) { hour in
                Text(verbatim: String(format: "%02d:00", hour)).tag(hour)
            }
        }
        .labelsHidden()
        .accessibilityLabel(start ? String.localized("Start hour") : String.localized("End hour"))
    }
}
