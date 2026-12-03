// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import SwiftUI

/// What every coding agent on this Mac has cost, added up.
///
/// **Deliberately not the account card.** That one is per provider, opened
/// from that provider's own pane, and answers "how heavily am I using this".
/// This answers a question no pane could answer before, because its subject is
/// not a provider: *across everything I use, where did the work go.* The
/// figures here are sums the card cannot show and splits it has no room for —
/// a share per agent, a ranking per model — and none of it appears on the
/// rail, which is for what is left rather than for what is gone.
///
/// **Only sources that leave local records.** Money is reconstructed from the
/// records and exports Pulse reads at models.dev's published rates; a provider
/// that reports its own statistics instead gives one token total per model and
/// no money at all, and folding that into a combined cost would put a figure
/// on the total that half of it cannot carry. An export can cover more than
/// this Mac, which is why the prose names records rather than a machine.
struct TokenSpendView: View {
    let summary: SpendSummary
    /// The agent being looked at on its own, or nil for the combined view.
    @Binding var focus: SpendAgent?
    /// That agent's figures, worked out over the same span. Built by the same
    /// function as the combined one, from a dictionary of one — so the split
    /// and the whole cannot drift apart or be counted differently.
    let focused: SpendSummary
    /// The model being looked at on its own — a name, which is what the
    /// summary is keyed by — or nil for the list. Cleared by `SettingsView`
    /// when the agent changes: a model opened under one agent means nothing
    /// under another.
    @Binding var modelFocus: String?
    /// That model's figures, from the same ledgers and the same span, narrowed
    /// to the agent on screen first where there is one. Kept beside the agent's
    /// own summary for the same reason that one is kept beside the combined:
    /// both come out of one function, so they cannot count a span two ways.
    let modelSummary: ModelSpendSummary
    /// Sources that are present — installed, or captured/exported to a folder
    /// Pulse reads — but produced no token records.
    ///
    /// **Not a zero reading and not a login prompt.** These are named at the
    /// foot of the combined pane so "nothing here" can be told from "nothing
    /// was read", without pretending their silence is a measurement or asking
    /// the reader to set anything up. A source that reports money but no
    /// tokens is here too: it has no usage records to show.
    let noRecords: [SpendAgent]
    /// Whether any present source held history a reader could only partly
    /// decode. Shown as one short, generic sentence; the readers' own English
    /// diagnostics never reach the view.
    let hasReadLimitations: Bool
    @Binding var span: SpendSpan
    /// The first and last day `SpendSpan.custom` counts.
    @Binding var customDays: ClosedRange<Date>
    /// The last twelve months to today, over the agent on screen where there is
    /// one. Independent of `span`: the "Token activity" chart is the long view.
    var activity = TokenActivity()
    @Binding var activityView: ActivityView
    /// Which list sits under the rhythm. Remembered with the other Token choices.
    @Binding var dimension: SpendGlanceDimension
    let isLoading: Bool
    var isSummarizing = false
    /// The glance window draws the span's token total and estimate itself.
    /// The combined view then omits that number row. An agent's own row stays:
    /// it is that agent, not the span.
    var hidesSpanHeadline = false
    /// Window rectangles of controls the glance test clicks. The settings pane
    /// does not draw this view.
    var onControlFrame: ((String, CGRect) -> Void)? = nil
    let refresh: () -> Void

    /// The combined total's money and token line. Hidden when the glance
    /// window already draws that span's figures. An open agent keeps its line.
    nonisolated static func showsNumberRow(hidesSpanHeadline: Bool, hasFocus: Bool) -> Bool {
        !hidesSpanHeadline || hasFocus
    }

    /// The menu button already shows "By agent" (or whichever dimension).
    /// A caption under that menu repeats it.
    nonisolated static let showsDimensionCaption = false

    /// Pricing and unread sources start as one line.
    @State private var notesExpanded = !SpendGlanceNotes.startsCollapsed

    /// Which column the day table is sorted by. Its own state rather than a
    /// setting: it is a way of reading the table in front of you, not a
    /// preference about the app.
    @State private var sort = DayColumn.date
    @State private var ascending = false
    /// How many rows a page holds, and which page is on screen. Ten by
    /// default: a table long enough to scroll past is a table nobody reads to
    /// the end of, and the span picker above is the coarse control.
    @State private var pageSize = 10
    @State private var page = 0
    /// The session list pages separately: it is hundreds of rows where the day
    /// table is tens, and a shared page number would jump both at once.
    @State private var sessionPageSize = 10
    @State private var sessionPage = 0
    /// Whether the model list is showing every model or just the first few.
    @State private var showAllModels = false

    /// Enough to see where the work goes without turning the pane into a
    /// table. The rest is in the ledger and nobody reads a fortieth row.
    private static let modelLimit = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let modelFocus {
                modelHeader(modelFocus)
            } else if let focus {
                agentHeader(focus)
            }

            SettingsGroup(String.localized("Span")) {
                SettingsRow(
                    String.localized("Counting"),
                    subtitle: String.localized("Read from local records and exports, priced at published API rates."),
                    symbol: "calendar"
                ) {
                    HStack(spacing: 8) {
                        Picker("", selection: $span) {
                            // Rolling, then calendar, then the open-ended and
                            // the reader's own: three kinds of question.
                            ForEach([SpendSpan.today, .week, .month, .quarter]) { Text($0.title).tag($0) }
                            Divider()
                            ForEach([SpendSpan.thisMonth, .lastMonth, .thisYear]) { Text($0.title).tag($0) }
                            Divider()
                            ForEach([SpendSpan.all, .custom]) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        // The picker's own title is empty and the row's label is
                        // to its left, which VoiceOver does not join to it.
                        .accessibilityLabel(String.localized("Counting"))
                        .frame(maxWidth: SettingsLayout.controlWidth, alignment: .trailing)

                        Button(String.localized("Rescan")) { refresh() }
                            .disabled(isLoading)
                            .accessibilityIdentifier("spend-glance-refresh")
                            .background(ControlFrameProbe(
                                id: "spend-glance-refresh",
                                onFrame: { id, rect in onControlFrame?(id, rect) }
                            ))
                    }
                }

                if span == .custom {
                    SettingsRowDivider()
                    SettingsRow(String.localized("Dates"), symbol: "calendar.badge.clock") {
                        customDatePickers
                    }
                }
            }

            // **A partial read is stated, not hidden.** A source can hold
            // history this Mac cannot decode (a compressed transcript) while
            // other records read fine; without this line the readable subset
            // would look like the whole. One generic sentence, in every
            // sub-view, and no control attached.
            if hasReadLimitations {
                Text(localized: "Some compressed records could not be read.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            // The span picker stays in every view, so narrowing the window
            // while looking at one agent or one model does not throw the reader
            // back out.
            if isSummarizing {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            } else if let modelFocus {
                if modelSummary.isEmpty {
                    nothingForModel(modelFocus)
                } else {
                    ModelSpendDetailView(model: modelSummary, priceChanged: refresh)
                }
            } else if let focus {
                if focused.isEmpty {
                    nothingForAgent(focus)
                } else {
                    total(focused)
                    speedSection(focused)
                    activitySection
                    kinds(focused)
                    streaks(focused)
                    if !isOneDay { hourly(focused) }
                    if !isOneDay { daily(focused) }
                    if focused.months.count > 1 { monthly(focused) }
                    if !focused.models.isEmpty { models(focused).id("models") }
                    if !focused.projects.isEmpty { projects(focused) }
                    if !focused.sessions.isEmpty { sessions(focused) }
                }
            } else if summary.isEmpty {
                empty
            } else {
                glanceBody(summary)
                CustomPricesGroup(changed: refresh)
            }

            notesBlock
        }
    }

    // MARK: - Nothing read from a source

    /// Pricing, a partial read, and the sources that produced no records.
    /// One secondary line until it is opened. Opened, the estimate and the
    /// unread sources are two labelled groups. The names wrap as chips, with
    /// the count in the heading, so the list is not one grey line per source.
    /// A model's own page carries its note, so this block is absent there.
    @ViewBuilder
    private var notesBlock: some View {
        if modelFocus == nil {
            let sections = SpendGlanceNotes.sections(
                summary: focus == nil ? summary : focused,
                unreadNames: focus == nil ? noRecords.map(\.displayName) : []
            )
            if !sections.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    notesDisclosure
                    if notesExpanded {
                        noteGroups(sections)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private var notesDisclosure: some View {
        Button {
            notesExpanded.toggle()
        } label: {
            HStack(spacing: 4) {
                Text(localized: "About these figures")
                    .font(.system(size: SpendQuietCopy.pointSize, weight: .medium))
                    .foregroundStyle(.secondary)
                Image(systemName: notesExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("spend-glance-notes")
    }

    /// Estimate first, then the unread sources. An empty group is left out.
    /// The order is `SpendGlanceNotesLayout.sectionOrder`.
    @ViewBuilder
    private func noteGroups(_ sections: SpendGlanceNoteSections) -> some View {
        let shown = SpendGlanceNotesLayout.groups(
            hasEstimate: !sections.estimate.isEmpty,
            hasUnread: !sections.unread.isEmpty
        )
        VStack(alignment: .leading, spacing: 8) {
            ForEach(shown, id: \.self) { group in
                noteGroup(group, sections: sections)
            }
        }
    }

    @ViewBuilder
    private func noteGroup(_ group: SpendGlanceNotesGroup, sections: SpendGlanceNoteSections) -> some View {
        switch group {
        case .estimate:
            noteCard(title: String.localized("About the estimate"), count: nil) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(sections.estimate) { line in
                        noteLine(line)
                    }
                }
            }
            .accessibilityIdentifier("spend-glance-notes-estimate")
        case .unread:
            noteCard(
                title: String.localized("No usage data read"),
                count: SpendGlanceNotesLayout.unreadHeadingShowsCount ? sections.unread.count : nil
            ) {
                SpendNoteChipFlow(spacing: 6, lineSpacing: 6) {
                    ForEach(Array(sections.unread.enumerated()), id: \.offset) { _, name in
                        unreadChip(name)
                    }
                }
            }
            .accessibilityIdentifier("spend-glance-notes-unread")
        }
    }

    /// A heading that reads as a heading, and the lines under it. The two
    /// groups stay apart so the estimate is not another paragraph above a
    /// column of names.
    private func noteCard<Content: View>(
        title: String,
        count: Int?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(verbatim: title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                if let count {
                    Text(verbatim: String(count))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                }
                Spacer(minLength: 0)
            }
            content()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func noteLine(_ line: SpendGlanceNote) -> some View {
        let row = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: "·")
                .font(.system(size: SpendQuietCopy.pointSize))
                .foregroundStyle(.tertiary)
            quietText(line.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if let help = line.help, !help.isEmpty {
            row.help(help)
        } else {
            row
        }
    }

    private func unreadChip(_ name: String) -> some View {
        Text(verbatim: name)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.07), in: Capsule())
    }

    /// A sentence that says nothing was measured. Smaller and secondary, so
    /// it does not read as the page's figure.
    private func quietText(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: SpendQuietCopy.pointSize))
            .foregroundStyle(SpendQuietCopy.isPrimary ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - One agent

    /// The way back, and what is being looked at. A row rather than a bare
    /// button: this pane has no navigation stack of its own, so the only thing
    /// saying "you have gone one level in" is on screen here.
    private func agentHeader(_ agent: SpendAgent) -> some View {
        Button {
            focus = nil
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                Text(localized: "All agents")
                    .font(.system(size: 12))
                Text(verbatim: "·")
                    .foregroundStyle(.secondary)
                if let icon = agent.iconResource { LobeIconView(resource: icon, size: 13) }
                Text(agent.displayName)
                    .font(.system(size: 12, weight: .medium))
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 4)
    }

    private func nothingForAgent(_ agent: SpendAgent) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: agent.displayName)
                .font(.system(size: 12, weight: .medium))
            quietText(String.localized("Nothing in this span"))
            quietText(String.localized("Try a longer span, or rescan."))
        }
        .padding(.horizontal, 4)
    }

    // MARK: - One model

    /// The way back, and which model is being looked at. Where the model was
    /// opened from an agent's own list the back label is that agent, because
    /// that is the list it returns to; from the combined list it is all models.
    private func modelHeader(_ name: String) -> some View {
        let back = focus.map(\.displayName) ?? String.localized("All models")

        return Button {
            modelFocus = nil
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                Text(back)
                    .font(.system(size: 12))
                Text(verbatim: "·")
                    .foregroundStyle(.secondary)
                // The maker's mark, as on the model's row and the agent's
                // header; the plain chip where the app has none.
                if let icon = RecapVendorMark.resource(forModel: name) {
                    LobeIconView(resource: icon, size: 13)
                } else {
                    Image(systemName: "cpu")
                        .font(.system(size: 11))
                        .accessibilityHidden(true)
                }
                Text(name)
                    .font(.system(size: 12, weight: .medium))
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 4)
    }

    private func nothingForModel(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name)
                .font(.system(size: 12, weight: .medium))
            quietText(String.localized("Nothing in this span"))
            quietText(String.localized("Try a longer span, or rescan."))
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Nothing to show

    private var empty: some View {
        VStack(alignment: .leading, spacing: 2) {
            quietText(isLoading ? String.localized("Reading…") : String.localized("Nothing yet"))
            // **No agent is promised and none is promised absent.** The
            // page reads records and exports from a catalogue of sources,
            // and any of them can be the one that has nothing; naming one
            // here would be wrong for everyone else.
            quietText(
                isLoading
                    ? String.localized("Going through local records and exports.")
                    : String.localized("No local records or exports have been found yet.")
            )
        }
        .padding(.horizontal, 4)
    }

    // MARK: - The figure

    private func total(_ summary: SpendSummary) -> some View {
        SettingsGroup(focus == nil ? String.localized("Total") : String.localized("This agent")) {
            VStack(alignment: .leading, spacing: 10) {
                // **An hour profile is complete only when its hours are the
                // whole day.** Some records carry a session or report date and
                // no hour, so summing the quarter-hour buckets can fall short
                // of the total; drawing it anyway would present a partial day
                // as the day's shape.
                let hoursComplete = Self.hoursComplete(summary)
                // **No price is not a price of zero.** When every token in
                // scope is unpriced there is no money figure to show; a
                // `$0.00` would read as a real, very cheap measurement. A
                // genuine free rate keeps its own real zero.
                let noPriceAtAll = summary.tokens > 0 && summary.unpricedTokens == summary.tokens
                // The amount covers only the priced subset when some tokens
                // had no price, or when the source itself could only attest to
                // part of its counts. Either way the figure is a partial one
                // and says so; only the all-unpriced case is no figure at all.
                let partialEstimate = !noPriceAtAll
                    && (summary.unpricedTokens > 0 || summary.hasPartialCounts)

                if Self.showsNumberRow(hidesSpanHeadline: hidesSpanHeadline, hasFocus: focus != nil) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if noPriceAtAll {
                            Text(localized: "Estimate unavailable")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(.secondary)
                        } else {
                            Text(SpendFormat.money(summary.cost))
                                .font(.system(size: 28, weight: .semibold))
                                .monospacedDigit()

                            if partialEstimate {
                                Text(localized: "Partial estimate")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text(String.localized("\(TokenCount.short(summary.tokens)) tokens"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                // **A day is not one bar.** Over any other span the bars are
                // days; over today there is only one of those, and the shape
                // worth seeing is the hours it was spread across.
                if isOneDay {
                    if hoursComplete {
                        HourProfile(hours: summary.hours)
                            .frame(height: 78)
                    } else {
                        // The existing unavailable line, in place of a shape
                        // that would be only part of the day.
                        Text(localized: "Hourly detail unavailable.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                } else if summary.days.count > 1 {
                    SpendBarChart(bars: summary.days.map { .init(date: $0.date, tokens: $0.tokens) })
                        .frame(height: 78)
                }

                HStack(spacing: 16) {
                    if isOneDay {
                        // Both captions read the hour series, so both are
                        // withheld when it does not cover the day rather than
                        // report a partial figure as the whole.
                        if hoursComplete {
                            SpendCaption(
                                String.localized("Active hours"),
                                String.localized("\("\(summary.activeHours)") of \("24")")
                            )
                            if let hour = summary.peakHour {
                                // Its own label: "busiest" is a day over every
                                // other span and an hour over this one, and
                                // Chinese names each of those outright.
                                SpendCaption(
                                    String.localized("Busiest hour"),
                                    "\(SpendFormat.hour(hour)) · \(TokenCount.short(summary.hours[hour] ?? 0))"
                                )
                            }
                        }
                    } else {
                        // Days with work on them, not days in the span: the
                        // second is the picker's own setting read back.
                        SpendCaption(
                            String.localized("Active days"),
                            String.localized("\("\(summary.activeDays)") of \("\(max(summary.days.count, 1))")")
                        )

                        if let busiest = summary.busiestDay, busiest.tokens > 0 {
                            SpendCaption(
                                String.localized("Busiest"),
                                "\(Self.shortDate(busiest.date)) · \(TokenCount.short(busiest.tokens))"
                            )
                        }
                    }

                    if focus == nil, summary.agents.count > 1 {
                        SpendCaption(String.localized("Agents"), "\(summary.agents.count)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
    }

    // MARK: - The year

    /// Not drawn for a Mac with no record at all: an empty grid would say
    /// "quiet" about days nothing was read for. A history that ends more than
    /// twelve months ago is drawn as a quiet year, because those days were
    /// read and nothing was in them.
    @ViewBuilder private var activitySection: some View {
        if !activity.isEmpty {
            TokenActivitySection(activity: activity, view: $activityView)
        }
    }

    // MARK: - What kind of token

    /// Recorded input, cache hits, output and an explicit unclassified remainder.
    ///
    /// **The split is the point, not the total.** These four are priced an
    /// order of magnitude apart — a cache read costs a tenth of fresh input on
    /// most price lists — so a bill that looks surprising next to a token
    /// count is usually explained here and nowhere else. The rows themselves
    /// are shared with the model detail, which is why they take a bare tally.
    private func kinds(_ summary: SpendSummary) -> some View {
        SettingsGroup(String.localized("By kind")) {
            // Explicit unclassified tokens keep their own row. A broken split
            // without a recorded remainder stays unavailable, never guessed.
            if summary.hasTokenBreakdown {
                TokenKindBreakdown(
                    tally: summary.tally,
                    unclassifiedTokens: summary.unclassifiedTokens,
                    // No cache column in any store behind it, or replies
                    // that never named the cache (a compatible endpoint).
                    readsUnreported: summary.tally.reportsNoCache || !summary.agents.isEmpty
                        && summary.agents.allSatisfy { !$0.agent.reportsCacheReads }
                )
            } else {
                SettingsRow(String.localized("Token breakdown unavailable.")) {
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Day by day

    /// Whether the span on screen is one calendar day, drawn by the hour.
    private var isOneDay: Bool { span.isOneDay(custom: customDays) }

    /// The first and last day, both counted, neither after today, and the
    /// first never after the last: each picker's range is held by the other.
    private var customDatePickers: some View {
        let today = Calendar.current.startOfDay(for: Date())
        return HStack(spacing: 6) {
            DatePicker("", selection: Binding(
                get: { customDays.lowerBound },
                set: {
                    let first = Calendar.current.startOfDay(for: $0)
                    customDays = first...max(customDays.upperBound, first)
                }
            ), in: ...today, displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.field)
            .accessibilityLabel(String.localized("First day"))

            Text(verbatim: "–")
                .foregroundStyle(.secondary)

            DatePicker("", selection: Binding(
                get: { customDays.upperBound },
                set: {
                    let last = Calendar.current.startOfDay(for: $0)
                    customDays = min(customDays.lowerBound, last)...last
                }
            ), in: ...today, displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.field)
            .accessibilityLabel(String.localized("Last day"))
        }
    }

    /// Every day in the span, with the split and the money beside it.
    ///
    /// **The rows are days with work on them**, not every day in the span: the
    /// chart above is the one that has to keep its gaps to stay a calendar,
    /// and a table of empty rows is a table you have to read past.
    private func daily(_ summary: SpendSummary) -> some View {
        // No cache column in any store behind it: a zero hit is unrecorded,
        // blank in the cell as in the sort.
        let cacheUnreported = !summary.agents.isEmpty && summary.agents.allSatisfy { !$0.agent.reportsCacheReads }
        let columns = DayColumn.allCases.filter { $0 != .unclassified || summary.unclassifiedTokens > 0 || sort == .unclassified }
        let rows = SpendSummary.sorted(
            summary.days.filter { $0.tokens > 0 }, by: sort, ascending: ascending,
            cacheUnreported: cacheUnreported
        )
        let pages = max((rows.count + pageSize - 1) / pageSize, 1)
        // Clamped rather than trusted: the span and the sort can both shorten
        // the table under a page that is already on screen.
        let current = min(max(page, 0), pages - 1)
        let shown = Array(rows.dropFirst(current * pageSize).prefix(pageSize))

        return SettingsGroup(String.localized("Day by day")) {
            VStack(spacing: 0) {
                Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 0) {
                    GridRow {
                        ForEach(columns) { column in
                            header(column)
                        }
                    }
                    .padding(.vertical, 8)

                    ForEach(shown) { day in
                        Divider().gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            Text(Self.tableDate(day.date))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            // Known kinds and the explicit remainder must
                            // reconcile. Unknown-only work has no measured
                            // input/output zeroes to show or sort by.
                            let complete = day.hasTokenBreakdown
                            cell(day.classifiedTally?.fresh)
                            cell(cacheUnreported && day.classifiedTally?.cacheRead == 0 ? nil : day.classifiedTally?.cacheRead)
                            cell(day.classifiedTally?.output)
                            if columns.contains(.unclassified) {
                                cell(complete ? day.unclassifiedTokens : nil)
                            }
                            cell(day.tokens)
                            // **An all-unpriced day is not a free day.** The
                            // day's own money is a priced subset; when nothing
                            // in it had a price the cell shows the same
                            // unavailable mark a model's day would, not
                            // `$0.00`. A partial day keeps its amount with the
                            // `*` the footnote explains.
                            CostText(
                                cost: day.tokens > 0 && day.unpricedTokens == day.tokens ? nil : day.cost,
                                unpriced: day.unpricedTokens
                            )
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .padding(.vertical, 5)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                if rows.count > (SpendPaging.sizes.first ?? 10) {
                    SettingsRowDivider()
                    SpendPageFooter(rows: rows.count, pageSize: $pageSize, page: $page)
                }
            }
        }
    }

    /// Clicking a column sorts by it; clicking the sorted one turns it around.
    private func header(_ column: DayColumn) -> some View {
        Button {
            page = 0
            if sort == column {
                ascending.toggle()
            } else {
                sort = column
                // A new column starts at the end people look at first: the
                // most recent day, or the largest figure.
                ascending = false
            }
        } label: {
            HStack(spacing: 2) {
                Text(column.title)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if sort == column {
                    Image(systemName: ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
            }
            .font(.system(size: 10, weight: sort == column ? .semibold : .regular))
            .foregroundStyle(sort == column ? .primary : .secondary)
            .frame(maxWidth: .infinity, alignment: column == .date ? .leading : .trailing)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// A known count shows the short form; an absent one — either a kind the
    /// day did not report, or a zero the store wrote — shows an em dash.
    private func cell(_ tokens: Int?) -> some View {
        Group {
            if let tokens, tokens > 0 {
                Text(TokenCount.short(tokens))
                    .foregroundStyle(AnyShapeStyle(.primary))
            } else {
                Text(verbatim: "—")
                    .foregroundStyle(AnyShapeStyle(.tertiary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private static func tableDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(LocalizationSource.locale))
    }

    // MARK: - When

    /// The hours of the day, as a profile.
    ///
    /// Read off the ledger's quarter-hour buckets, which are the only place
    /// the time of day survives — a day has already thrown it away.
    private func hourly(_ summary: SpendSummary) -> some View {
        SettingsGroup(String.localized("By hour")) {
            if Self.hoursComplete(summary) {
                HourProfile(hours: summary.hours)
                    .frame(height: 66)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            } else {
                SettingsRow(String.localized("Hourly detail unavailable.")) {
                    EmptyView()
                }
            }
        }
    }

    /// Whether the quarter-hour buckets account for every token in the span.
    ///
    /// A record with only session- or report-level timing contributes to the
    /// total and to no hour, so a short sum is the signal that the profile
    /// cannot stand for the whole. Equality is the test, not "has any hours".
    private static func hoursComplete(_ summary: SpendSummary) -> Bool {
        summary.hours.values.reduce(0, +) == summary.tokens
    }

    /// Whether any row shows an amount with a `*` beside it — a partly priced
    /// agent, day or month. A row that priced nothing shows an em dash instead,
    /// and a row that priced everything has no `*`, so neither needs the
    /// legend.
    nonisolated fileprivate static func hasPartialAmounts(_ summary: SpendSummary) -> Bool {
        func partial(_ unpriced: Int, _ tokens: Int) -> Bool {
            unpriced > 0 && unpriced < tokens
        }
        return summary.agents.contains { partial($0.unpricedTokens, $0.tokens) }
            || summary.days.contains { partial($0.unpricedTokens, $0.tokens) }
            || summary.months.contains { partial($0.unpricedTokens, $0.tokens) }
            || summary.projects.contains { partial($0.unpricedTokens, $0.tokens) }
            || summary.sessions.contains { partial($0.session.unpricedTokens, $0.session.tokens) }
    }

    /// Whole months, for the spans long enough to have more than one.
    private func monthly(_ summary: SpendSummary) -> some View {
        SettingsGroup(String.localized("By month")) {
            VStack(spacing: 0) {
                ForEach(Array(summary.months.reversed().enumerated()), id: \.element.id) { index, month in
                    if index > 0 { SettingsRowDivider() }
                    SettingsRow(
                        month.date.formatted(.dateTime.year().month(.wide).locale(LocalizationSource.locale)),
                        subtitle: String.localized("\(TokenCount.short(month.tokens)) tokens")
                    ) {
                        // The same rule as a day row: a month whose tokens
                        // were all unpriced has no amount to show, and a
                        // partly priced month keeps its `*`.
                        CostText(
                            cost: month.tokens > 0 && month.unpricedTokens == month.tokens ? nil : month.cost,
                            unpriced: month.unpricedTokens
                        )
                        .font(.system(size: 12))
                    }
                }
            }
        }
    }

    // MARK: - The pattern

    /// Which days, rather than how much — and the habits that follow from it.
    ///
    /// The bar chart above answers "how heavy was each day"; this answers
    /// "which days, and how consistently". Same data, and the second question
    /// is not readable off the first: a run of light days and a run of gaps
    /// look alike in a bar chart and are opposites here.
    /// How consistently, and when.
    private func streaks(_ summary: SpendSummary) -> some View {
        let hoursComplete = Self.hoursComplete(summary)
        let spread = UsageRhythm.spreadsAcrossTheRow
        return SettingsGroup(String.localized("Pattern")) {
            HStack(spacing: 16) {
                rhythmCaption(
                    String.localized("Current streak"),
                    String.localized("\("\(summary.currentStreak)") days"),
                    spread: spread
                )
                rhythmCaption(
                    String.localized("Longest streak"),
                    String.localized("\("\(summary.longestStreak)") days"),
                    spread: spread
                )
                // Only a complete hour series has a peak worth naming.
                if hoursComplete, let hour = summary.peakHour {
                    rhythmCaption(String.localized("Peak hour"), SpendFormat.hour(hour), spread: spread)
                }
                // Named for what it ranks by. "Favourite" read as the model
                // used most often, and the ranking is tokens — cache reads
                // and all, which puts whichever model re-reads the longest
                // context first.
                if let model = summary.models.first {
                    rhythmCaption(String.localized("Most tokens"), model.name, spread: spread)
                }
            }
            .frame(maxWidth: .infinity, alignment: spread ? .center : .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
    }

    private func rhythmCaption(_ title: String, _ value: String, spread: Bool) -> some View {
        SpendCaption(title, value)
            .frame(maxWidth: spread ? .infinity : nil, alignment: .center)
    }

    /// Token activity, then Performance when the span has a timed reply or a
    /// classified split, then the rhythm, and one breakdown.
    @ViewBuilder
    private func glanceBody(_ summary: SpendSummary) -> some View {
        ForEach(TokenGlanceSection.order, id: \.self) { section in
            switch section {
            case .tokenActivity:
                activitySection
            case .performance:
                speedSection(summary)
            case .usageRhythm:
                streaks(summary)
            case .dimension:
                dimensionBlock(summary)
            }
        }
    }

    /// The span, then each model that has a speed, a first-token wait, or a
    /// classified split. Absent when the span has none of those — not a zero.
    /// A column with no figure anywhere is left out. The unit on a speed is
    /// `tok/s`. There is no note under the table. The rows use the compact
    /// density: a settings row's padding left this list empty.
    @ViewBuilder
    private func speedSection(_ summary: SpendSummary) -> some View {
        if let section = SpendSpeedSection.make(summary: summary) {
            SettingsGroup(section.title) {
                PerformanceTable(section: section)
            }
            .accessibilityIdentifier("spend-glance-speed-section")
        }
    }

    /// The menu, and only the list it names. The other three stay off the page.
    /// The list has no caption: the menu button already shows the choice.
    @ViewBuilder
    private func dimensionBlock(_ summary: SpendSummary) -> some View {
        Picker(String.localized("Break down by"), selection: $dimension) {
            ForEach(SpendGlanceDimension.allCases) { item in
                Text(verbatim: item.title).tag(item)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .accessibilityLabel(String.localized("Break down by"))
        .accessibilityIdentifier("spend-glance-dimension")
        .frame(maxWidth: SettingsLayout.controlWidth, alignment: .leading)
        .padding(.horizontal, 4)

        switch dimension {
        case .model:
            if summary.models.isEmpty { quietText(String.localized("Nothing in this span")).padding(.horizontal, 4) }
            else { models(summary, titled: Self.showsDimensionCaption).id("models") }
        case .agent:
            if summary.agents.isEmpty { quietText(String.localized("Nothing in this span")).padding(.horizontal, 4) }
            else { agentRows(summary, titled: Self.showsDimensionCaption) }
        case .project:
            if summary.projects.isEmpty { quietText(String.localized("Nothing in this span")).padding(.horizontal, 4) }
            else { projects(summary, titled: Self.showsDimensionCaption) }
        case .session:
            if summary.sessions.isEmpty { quietText(String.localized("Nothing in this span")).padding(.horizontal, 4) }
            else { sessions(summary, titled: Self.showsDimensionCaption) }
        }
    }

    // MARK: - Where it went

    private func agentRows(_ summary: SpendSummary, titled: Bool = true) -> some View {
        SettingsGroup(titled ? String.localized("By agent") : nil) {
            ForEach(Array(summary.agents.enumerated()), id: \.element.id) { index, agent in
                if index > 0 { SettingsRowDivider() }

                // The whole row opens the agent, not a disclosure arrow at
                // the end of it: the row is what the reader is looking at, and
                // a target the width of a chevron is a target most people miss.
                Button {
                    focus = agent.agent
                } label: {
                    SettingsRow(
                        agent.agent.displayName,
                        subtitle: String.localized("\(TokenCount.short(agent.tokens)) tokens"),
                        icon: agent.agent.iconResource
                    ) {
                        HStack(spacing: 10) {
                            ShareBar(share: summary.tokens > 0
                                ? Double(agent.tokens) / Double(summary.tokens)
                                : 0)
                                .frame(width: 64, height: 6)

                            // A cost-only agent whose tokens were all
                            // unpriced shows no amount rather than `$0.00`; a
                            // partly priced one keeps its `*`.
                            CostText(
                                cost: agent.tokens > 0 && agent.unpricedTokens == agent.tokens
                                    ? nil : agent.cost,
                                unpriced: agent.unpricedTokens
                            )
                            .font(.system(size: 12))
                            .frame(width: 76, alignment: .trailing)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    // A button's label does not take clicks where the row's
                    // own background is transparent, which is most of it.
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// One row a model, and **the whole row opens it** — the same shape the
    /// agent list uses, because a target the width of a chevron is a target
    /// most people miss.
    ///
    /// The same rows serve the combined list and one agent's: which ledgers are
    /// behind them is `SettingsView`'s job. The row ranks by tokens, which is
    /// what the combined page can sum without pricing each model; the API
    /// estimate for one model lives behind the row, in its drill-down.
    private func models(_ summary: SpendSummary, titled: Bool = true) -> some View {
        let shown = showAllModels
            ? summary.models
            : Array(summary.models.prefix(Self.modelLimit))

        return SettingsGroup(titled ? String.localized("By model") : nil) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, model in
                if index > 0 { SettingsRowDivider() }

                Button {
                    modelFocus = model.name
                } label: {
                    SettingsRow(
                        model.name,
                        // Which agents sent work to it — one model can belong
                        // to two, and the row would otherwise look like it
                        // belongs to whichever is listed first above.
                        subtitle: model.agents.map(\.displayName).joined(separator: " · "),
                        // The maker's mark, by the name (`RecapVendorMark`).
                        // A model of a maker the app has no mark for gets a
                        // plain chip, never another company's mark, and keeps
                        // its title level with the rest.
                        icon: RecapVendorMark.resource(forModel: model.name),
                        symbol: "cpu"
                    ) {
                        HStack(spacing: 10) {
                            ShareBar(share: model.share)
                                .frame(width: 64, height: 6)

                            // The amount over its tokens, in one column of a
                            // fixed width, so every row's bar starts at the
                            // same place however long its figures are.
                            VStack(alignment: .trailing, spacing: 2) {
                                CostText(cost: model.cost, unpriced: model.unpricedTokens)
                                    .font(.system(size: 13))
                                Text(String.localized("\(TokenCount.short(model.tokens)) tokens"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                            .frame(width: 92, alignment: .trailing)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    // A button's label does not take clicks where the row's own
                    // background is transparent, which is most of it.
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(String.localized("Show this model's details"))
            }

            // More models than fit a glance are still all reachable: the first
            // few are a preview, and this opens the rest rather than hiding
            // them behind the span picker.
            if summary.models.count > Self.modelLimit {
                SettingsRowDivider()
                Button {
                    showAllModels.toggle()
                } label: {
                    SettingsRow(showAllModels
                        ? String.localized("Show fewer")
                        : String.localized("Show all models")) {
                        Image(systemName: showAllModels ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Where the work happened

    /// One row per project identity, with ambiguous directory names expanded.
    private func projects(_ summary: SpendSummary, titled: Bool = true) -> some View {
        // **Of all the work, not of the work with a project.** Sessions with
        // no directory (Codex's path carries none) have no row here, and
        // dividing by the projects alone drew each bar larger than its share
        // beside every other section's.
        let total = max(summary.tokens, 1)

        return SettingsGroup(titled ? String.localized("By project") : nil) {
            VStack(spacing: 0) {
                ForEach(Array(summary.projects.prefix(Self.modelLimit).enumerated()), id: \.element.id) { index, project in
                    if index > 0 { SettingsRowDivider() }

                    SettingsRow(
                        project.name,
                        subtitle: String.localized("\("\(project.sessions)") sessions · last used \(Self.shortDate(project.lastUsed))")
                    ) {
                        HStack(spacing: 10) {
                            ShareBar(share: Double(project.tokens) / Double(total))
                                .frame(width: 64, height: 6)

                            CostText(cost: project.estimatedCost, unpriced: project.unpricedTokens)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }
        }
    }

    /// One row a transcript, newest first.
    private func sessions(_ summary: SpendSummary, titled: Bool = true) -> some View {
        let rows = summary.sessions
        let pages = max((rows.count + sessionPageSize - 1) / sessionPageSize, 1)
        let current = min(max(sessionPage, 0), pages - 1)
        let shown = Array(rows.dropFirst(current * sessionPageSize).prefix(sessionPageSize))

        return SettingsGroup(titled ? String.localized("By session") : nil) {
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { SettingsRowDivider() }

                    SettingsRow(
                        // What the conversation was called (`SessionLabel`):
                        // the directory is the fallback, then "Untitled
                        // conversation" — never the transcript's file name.
                        row.session.label(projectName: summary.projectName(for: row)),
                        subtitle: Self.sessionSubtitle(row, project: summary.projectName(for: row)),
                        icon: row.agent.iconResource
                    ) {
                        HStack(spacing: 10) {
                            Text(String.localized("\(TokenCount.short(row.session.tokens)) tokens"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            CostText(cost: row.session.estimatedCost, unpriced: row.session.unpricedTokens)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }

                if rows.count > (SpendPaging.sizes.first ?? 10) {
                    SettingsRowDivider()
                    SpendPageFooter(rows: rows.count, pageSize: $sessionPageSize, page: $sessionPage)
                }
            }
        }
    }

    /// When it ran and for how long, and the file's own name where the row's
    /// title is already the directory.
    private static func sessionSubtitle(_ row: SpendSummary.Session, project: String?) -> String {
        let when = row.session.end.formatted(
            .dateTime.month(.abbreviated).day().hour().minute().locale(LocalizationSource.locale)
        )
        // The directory belongs here once the title has taken the row's own
        // line — it is what tells two conversations about the same thing
        // apart.
        guard let project, row.session.namesItself() else { return when }
        return "\(when) · \(project)"
    }

    // MARK: - What the figures are not

    // The sentences live in `SpendGlanceNotes`. The page shows them behind
    // one line, collapsed until the reader opens it. Opened, the estimate
    // and the unread sources are two groups, and the names wrap.

    // MARK: - Formatting

    private static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(LocalizationSource.locale))
    }
}

/// The Performance table. One header, the span, then each model. Columns
/// come from `SpendSpeedSection.columns`, so a figure nobody recorded is
/// not an empty column of dashes.
private struct PerformanceTable: View {
    let section: SpendSpeedSection

    var body: some View {
        VStack(spacing: 0) {
            row(name: "", figures: nil, header: true, emphasized: false)
            if let overall = section.overall {
                SettingsRowDivider(leadingInset: SpendSpeedLayout.horizontalPadding)
                row(name: section.overallTitle, figures: overall, header: false, emphasized: true)
                    .accessibilityIdentifier("spend-glance-speed")
            }
            ForEach(section.models) { model in
                SettingsRowDivider(leadingInset: SpendSpeedLayout.horizontalPadding)
                row(name: model.name, figures: model.figures, header: false, emphasized: false)
            }
        }
        .padding(.vertical, 2)
    }

    private func row(
        name: String,
        figures: SpendSpeedSection.Figures?,
        header: Bool,
        emphasized: Bool
    ) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: name)
                .font(.system(size: SpendSpeedLayout.titlePointSize, weight: emphasized ? .medium : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: 88, maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(header)

            ForEach(section.columns.shown, id: \.self) { column in
                cell(column, figures: figures, header: header, emphasized: emphasized)
                    .frame(width: column.width, alignment: .trailing)
            }
        }
        .padding(.horizontal, SpendSpeedLayout.horizontalPadding)
        .padding(.vertical, SpendSpeedLayout.verticalPadding)
        .frame(minHeight: SpendSpeedLayout.minimumHeight, alignment: .center)
    }

    @ViewBuilder
    private func cell(
        _ column: SpendSpeedSection.Column,
        figures: SpendSpeedSection.Figures?,
        header: Bool,
        emphasized: Bool
    ) -> some View {
        if header {
            headerText(column)
        } else {
            let text = figures?.text(column)
            let label = Text(verbatim: text ?? SpendSpeedSection.missing)
                .font(.system(
                    size: SpendSpeedLayout.valuePointSize,
                    weight: emphasized && text != nil ? .medium : .regular
                ))
                .monospacedDigit()
                .foregroundStyle(text == nil ? AnyShapeStyle(.tertiary) : (emphasized ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(title(column))
                .accessibilityValue(text ?? SpendSpeedSection.missing)
            if let exact = figures?.exact(column) {
                label.help(SpendFormat.tokens(exact))
            } else {
                label
            }
        }
    }

    private func headerText(_ column: SpendSpeedSection.Column) -> some View {
        let text = Text(verbatim: title(column))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityAddTraits(.isHeader)
        return Group {
            if let help = help(column) {
                text.help(help)
            } else {
                text
            }
        }
    }

    private func title(_ column: SpendSpeedSection.Column) -> String {
        switch column {
        case .cacheHitRate: String.localized("Cache hit rate")
        case .cache: String.localized("Cache")
        case .cacheWrite: String.localized("Cache write")
        case .input: String.localized("Input")
        case .output: String.localized("Output")
        case .unclassified: String.localized("Unclassified")
        case .speed: "tok/s"
        case .firstToken: String.localized("First token")
        }
    }

    /// What the column is. The cell's own help is the exact count.
    private func help(_ column: SpendSpeedSection.Column) -> String? {
        switch column {
        case .cache:
            String.localized("Recorded cache hits. Unreported cache use is not estimated.")
        case .cacheWrite:
            String.localized("Recorded cache writes. Already included in Input.")
        case .input:
            String.localized("Recorded input, with reported cache hits counted separately.")
        case .output:
            String.localized("Model output as recorded by each agent.")
        case .unclassified:
            String.localized("Reported tokens without a usable category breakdown.")
        case .cacheHitRate, .speed, .firstToken:
            nil
        }
    }
}

/// The sentences under the Token lists. Collapsed to one line until opened.
struct SpendGlanceNote: Equatable, Identifiable {
    var text: String
    /// Model names for the unpriced-count sentence. Not drawn as its own line.
    var help: String?
    var id: String { text }
}

/// The opened notes: the estimate, then each source that produced no records.
/// The page wraps the names as chips. Joining them into one sentence was a
/// wall of text, and one name per line made the same wall vertical.
struct SpendGlanceNoteSections: Equatable {
    var estimate: [SpendGlanceNote]
    var unread: [String]

    var isEmpty: Bool { estimate.isEmpty && unread.isEmpty }
}

/// Which opened group is on screen, and how the unread names share a line.
enum SpendGlanceNotesGroup: String, Equatable, Hashable, Sendable {
    case estimate
    case unread
}

enum SpendGlanceNotesLayout {
    /// Names wrap as chips. One name per line is the column in the screenshot.
    static let unreadNamesAreChips = true
    /// The unread heading carries the count, so the list has a size before it is read.
    static let unreadHeadingShowsCount = true
    /// Estimate, then the sources that produced no records.
    static let sectionOrder: [SpendGlanceNotesGroup] = [.estimate, .unread]

    static func groups(hasEstimate: Bool, hasUnread: Bool) -> [SpendGlanceNotesGroup] {
        sectionOrder.filter { group in
            switch group {
            case .estimate: hasEstimate
            case .unread: hasUnread
            }
        }
    }

    struct ChipRow: Equatable, Sendable {
        var indexes: [Int]
    }

    /// How names share a line. A width of zero or less puts each name on its
    /// own line: there is no row to share. A name wider than the row still
    /// takes a line, so nothing is dropped.
    static func chipRows(itemWidths: [CGFloat], containerWidth: CGFloat, spacing: CGFloat) -> [ChipRow] {
        guard !itemWidths.isEmpty else { return [] }
        var rows: [ChipRow] = []
        var current: [Int] = []
        var used: CGFloat = 0
        for (index, item) in itemWidths.enumerated() {
            let gap: CGFloat = current.isEmpty ? 0 : spacing
            let fits = containerWidth <= 0
                ? current.isEmpty
                : used + gap + item <= containerWidth || current.isEmpty
            if fits {
                current.append(index)
                used += gap + item
            } else {
                rows.append(ChipRow(indexes: current))
                current = [index]
                used = item
            }
        }
        if !current.isEmpty {
            rows.append(ChipRow(indexes: current))
        }
        return rows
    }
}

/// Chips that wrap onto the next line. The row breaks are `SpendGlanceNotesLayout.chipRows`.
private struct SpendNoteChipFlow: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard !sizes.isEmpty else { return CGSize(width: proposal.width ?? 0, height: 0) }
        let widths = sizes.map(\.width)
        // A nil or infinite proposal is "as wide as the chips need", not the
        // largest finite number. That number is finite, and treating it as a
        // container would report a row wider than the window.
        let width: CGFloat
        if let offered = proposal.width, offered.isFinite {
            width = offered
        } else {
            width = widths.reduce(0, +) + spacing * CGFloat(max(widths.count - 1, 0))
        }
        let rows = SpendGlanceNotesLayout.chipRows(
            itemWidths: widths,
            containerWidth: max(width, 0),
            spacing: spacing
        )
        let height = Self.height(of: rows, sizes: sizes, lineSpacing: lineSpacing)
        return CGSize(width: max(width, 0), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = bounds.width > 0 ? bounds.width : (proposal.width ?? 0)
        let rows = SpendGlanceNotesLayout.chipRows(
            itemWidths: sizes.map(\.width),
            containerWidth: width,
            spacing: spacing
        )
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            var rowHeight: CGFloat = 0
            for index in row.indexes {
                let size = sizes[index]
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
            y += rowHeight + lineSpacing
        }
    }

    private static func height(of rows: [SpendGlanceNotesLayout.ChipRow], sizes: [CGSize], lineSpacing: CGFloat) -> CGFloat {
        guard !rows.isEmpty else { return 0 }
        var total: CGFloat = 0
        for (offset, row) in rows.enumerated() {
            let rowHeight = row.indexes.map { sizes[$0].height }.max() ?? 0
            total += rowHeight
            if offset + 1 < rows.count { total += lineSpacing }
        }
        return total
    }
}

enum SpendGlanceNotes {
    /// The page opens with the sentences hidden.
    static let startsCollapsed = true

    static func sections(summary: SpendSummary, unreadNames: [String]) -> SpendGlanceNoteSections {
        var estimate: [SpendGlanceNote] = []
        if !summary.isEmpty {
            estimate.append(SpendGlanceNote(
                text: String.localized("Usage records, estimated at published API rates—not an actual bill."),
                help: nil
            ))
            if summary.usesCustomPrices {
                estimate.append(SpendGlanceNote(
                    text: String.localized("Some models use prices you set."),
                    help: nil
                ))
            }
            if summary.hasPartialCounts {
                estimate.append(SpendGlanceNote(text: String.localized("Counts may be incomplete."), help: nil))
            }
            if TokenSpendView.hasPartialAmounts(summary) {
                estimate.append(SpendGlanceNote(text: String.localized("Excludes unpriced tokens."), help: nil))
            }
            if summary.hasAggregateTiming {
                estimate.append(SpendGlanceNote(text: String.localized("Some records use session report dates."), help: nil))
            }
            if !summary.unpricedModels.isEmpty {
                estimate.append(SpendGlanceNote(
                    text: String.localized("\("\(summary.unpricedModels.count)") models without public pricing: tokens only."),
                    help: summary.unpricedModels.joined(separator: ", ")
                ))
            }
        }
        return SpendGlanceNoteSections(estimate: estimate, unread: unreadNames)
    }
}

/// How far back the pane counts.
///
/// Not the card's fixed month: the question here is "where has it all gone",
/// which is asked over a week and over a year, and the answer changes shape at
/// each end.
enum SpendSpan: String, CaseIterable, Identifiable, Sendable {
    case today
    case week
    case month
    case quarter
    // Calendar periods beside the rolling ones: "last month" as a bill reads
    // it is not the last 30 days.
    case thisMonth
    case lastMonth
    case thisYear
    case all
    /// The reader's own first and last day, kept in `AppSettings.spendCustomDays`.
    case custom

    /// The span a new install opens on. A saved choice is kept
    /// (`AppSettings.spendSpan`); only a missing key uses this.
    static let `default` = SpendSpan.today

    var id: String { rawValue }

    /// The rolling spans' length in days; nil for the calendar periods, the
    /// reader's own dates and everything.
    var days: Int? {
        switch self {
        // One day, which is the day in progress rather than the last
        // twenty-four hours: the ledger's rows are local midnights.
        case .today: 1
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .thisMonth, .lastMonth, .thisYear, .all, .custom: nil
        }
    }

    /// The local midnight counting starts at and the one it stops before;
    /// nil for an open edge (from the first record, or through today).
    /// `custom` is the reader's first and last day, both counted.
    func bounds(custom: ClosedRange<Date>, now: Date = Date(),
                calendar: Calendar = .current) -> (from: Date?, until: Date?) {
        let today = calendar.startOfDay(for: now)
        func start(of component: Calendar.Component) -> Date? {
            calendar.dateInterval(of: component, for: today)?.start
        }
        switch self {
        case .today, .week, .month, .quarter:
            return (days.flatMap { calendar.date(byAdding: .day, value: -($0 - 1), to: today) }, nil)
        case .thisMonth:
            return (start(of: .month), nil)
        case .lastMonth:
            let thisMonth = start(of: .month)
            return (thisMonth.flatMap { calendar.date(byAdding: .month, value: -1, to: $0) }, thisMonth)
        case .thisYear:
            return (start(of: .year), nil)
        case .all:
            return (nil, nil)
        case .custom:
            let first = calendar.startOfDay(for: custom.lowerBound)
            let last = calendar.startOfDay(for: custom.upperBound)
            return (first, calendar.date(byAdding: .day, value: 1, to: last))
        }
    }

    /// Whether the span is a single calendar day, which the pane draws by the
    /// hour rather than as one bar.
    func isOneDay(custom: ClosedRange<Date>, calendar: Calendar = .current) -> Bool {
        switch self {
        case .today: true
        case .custom: calendar.isDate(custom.lowerBound, inSameDayAs: custom.upperBound)
        default: false
        }
    }

    var title: String { title(in: LocalizationSource.bundle) }

    /// The same words from one language's table. The property follows the
    /// app's current language; a test names the table so the runner's
    /// language cannot change the sentence between two lookups.
    func title(in bundle: Bundle) -> String {
        switch self {
        // Interpolate a string, never the integer: an `Int` in a localization
        // key produces `%lld`, which will not match a `%@` entry.
        case .today: String(localized: "Today", bundle: bundle)
        case .week: String(localized: "Last \("7") days", bundle: bundle)
        case .month: String(localized: "Last \("30") days", bundle: bundle)
        case .quarter: String(localized: "Last \("90") days", bundle: bundle)
        case .thisMonth: String(localized: "This month", bundle: bundle)
        case .lastMonth: String(localized: "Last month", bundle: bundle)
        case .thisYear: String(localized: "This year", bundle: bundle)
        case .all: String(localized: "All time", bundle: bundle)
        case .custom: String(localized: "Custom range", bundle: bundle)
        }
    }
}

/// The day table's columns, which are also what it can be sorted by.
enum DayColumn: String, CaseIterable, Identifiable, Sendable {
    case date
    /// New input, cache writes included (`TokenTally.fresh`).
    case fresh
    case cacheRead
    case output
    case unclassified
    case total
    case cost

    var id: String { rawValue }

    var title: String {
        switch self {
        case .date: .localized("Date")
        // Short, because columns of Chinese headings in a settings pane are a
        // table that wraps.
        case .fresh: .localized("Input")
        case .cacheRead: .localized("Cached")
        case .output: .localized("Output")
        case .unclassified: .localized("Unclassified")
        case .total: .localized("Total")
        case .cost: .localized("Cost")
        }
    }
}
