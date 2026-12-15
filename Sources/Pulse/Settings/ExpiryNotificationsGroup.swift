// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import SwiftUI

struct ExpiryNotificationsGroup: View {
    let store: UsageStore
    let settings: AppSettings
    let alerts: UsageAlerts

    @State private var showsDates = false
    @State private var draft: [LocalCreditExpiry] = []

    var body: some View {
        NotificationDisclosure(
            String.localized("Reset card expiry"),
            symbol: "arrow.counterclockwise.circle"
        ) {
            resetCardRows
            SettingsRowDivider()
            ExpiryEscalationControls(settings: settings, alerts: alerts, section: .automatic)
        }

        SettingsRowDivider()

        NotificationDisclosure(
            String.localized("Credits expiry"),
            symbol: "calendar.badge.clock"
        ) {
            creditRows
        }

        SettingsRowDivider()

        NotificationDisclosure(
            String.localized("Reset card and Credits pop-ups"),
            symbol: "macwindow"
        ) {
            ExpiryEscalationControls(settings: settings, alerts: alerts, section: .popup)
        }
    }

    @ViewBuilder
    private var resetCardRows: some View {
        SettingsRow(
            String.localized("Remind before expiry"),
            subtitle: String.localized("Remind me before an unused reset card expires."),
            symbol: "bell",
            nested: true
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
            ExpiryScheduleRow(hours: schedule(resetCard: true)) { hours in
                settings.resetCardReminderHours = hours
                alerts.considerReminders()
            }
        }
    }

    @ViewBuilder
    private var creditRows: some View {
        SettingsRow(
            String.localized("Remind before expiry"),
            subtitle: String.localized("Uses reported expiry dates and any ChatGPT dates you add."),
            symbol: "bell",
            nested: true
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
            ExpiryScheduleRow(hours: schedule(resetCard: false)) { hours in
                settings.usageCreditReminderHours = hours
                alerts.considerReminders()
            }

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

    private func schedule(resetCard: Bool) -> [Int] {
        let custom = resetCard ? settings.resetCardReminderHours : settings.usageCreditReminderHours
        if !custom.isEmpty { return custom }
        let legacy = resetCard ? settings.resetCardExpiryLead : settings.usageCreditExpiryLead
        return [legacy == .legacy ? 24 : legacy.rawValue]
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

private struct ExpiryScheduleRow: View {
    enum Unit: Int, CaseIterable {
        case hour = 1, day = 24
        var label: String { self == .hour ? .localized("Hours") : .localized("Days") }
    }

    struct Entry: Identifiable {
        let id = UUID()
        var number: String
        var unit: Unit

        init(hours: Int) {
            unit = hours.isMultiple(of: 24) ? .day : .hour
            number = String(hours / unit.rawValue)
        }

        var hours: Int? {
            guard let value = Int(number.trimmingCharacters(in: .whitespacesAndNewlines)),
                  (1...(ExpirySchedule.maxHours / unit.rawValue)).contains(value) else { return nil }
            return value * unit.rawValue
        }
    }

    let hours: [Int]
    let onSave: ([Int]) -> Void
    @State private var showing = false
    @State private var entries: [Entry] = []

    private var valid: Bool {
        let entered = entries.compactMap { $0.hours }
        return !entries.isEmpty && entered.count == entries.count && Set(entered).count == entered.count
    }

    var body: some View {
        SettingsRow(String.localized("How early"), symbol: "hourglass", nested: true) {
            HStack(spacing: 8) {
                Text(summary)
                    .foregroundStyle(.secondary)
                Button(String.localized("Edit times")) {
                    entries = hours.map { Entry(hours: $0) }
                    showing = true
                }
                .popover(isPresented: $showing, arrowEdge: .trailing) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(localized: "How early").font(.headline)
                        ForEach($entries) { $entry in
                            HStack {
                                TextField("", text: $entry.number)
                                    .frame(width: 64)
                                    .accessibilityLabel(String.localized("Number"))
                                Picker("", selection: $entry.unit) {
                                    ForEach(Unit.allCases, id: \.self) { unit in
                                        Text(unit.label).tag(unit)
                                    }
                                }
                                .labelsHidden()
                                .accessibilityLabel(String.localized("Time unit"))
                                Button {
                                    entries.removeAll { $0.id == entry.id }
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .accessibilityLabel(String.localized("Remove"))
                                .disabled(entries.count <= 1)
                            }
                        }
                        HStack {
                            Button(String.localized("Add time")) {
                                let taken = Set(entries.compactMap { $0.hours })
                                if let next = (1...ExpirySchedule.maxHours).first(where: { !taken.contains($0) }) {
                                    entries.append(Entry(hours: next))
                                }
                            }
                            .disabled(entries.count >= ExpirySchedule.maxStages)
                            Spacer()
                            Button(String.localized("Cancel")) { showing = false }
                                .keyboardShortcut(.cancelAction)
                            Button(String.localized("Save")) {
                                onSave(ExpirySchedule.normalized(entries.compactMap { $0.hours }))
                                showing = false
                            }
                            .keyboardShortcut(.defaultAction)
                            .disabled(!valid)
                        }
                    }
                    .padding(14)
                    .frame(width: 390)
                }
            }
        }
    }

    private var summary: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return hours.map { formatter.string(from: TimeInterval($0) * 3_600) ?? String($0) }.joined(separator: ", ")
    }
}

private struct ExpiryEscalationControls: View {
    enum Section { case popup, automatic }

    let settings: AppSettings
    let alerts: UsageAlerts
    let section: Section
    @State private var confirmAutomatic = false

    var body: some View {
        switch section {
        case .popup:
            SettingsRow(
                String.localized("Bring a reminder to the front"),
                subtitle: String.localized("Only on weekdays during the hours below."),
                symbol: "macwindow",
                nested: true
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

        case .automatic:
            SettingsRow(
                String.localized("Automatically use a Codex reset card"),
                subtitle: String.localized("Only an available, expiring card. Never buys a reset or spends usage credits."),
                symbol: "arrow.counterclockwise",
                nested: true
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
