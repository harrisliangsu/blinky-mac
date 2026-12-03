// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import AppKit
import SwiftUI

/// Layout constants for the detail bubble, shared with
/// `FloatingPanelController.Layout` and `FloatingUsagePanelView`'s alignment
/// math so the AppKit frame and the SwiftUI content never drift apart.
enum DetailCardLayout {
    static var width: CGFloat { 250 * PanelMetrics.scale }
    static var padding: CGFloat { 18 * PanelMetrics.scale }
    /// The rings' own curve: the outer edge of a ring's stroke, 20pt at standard
    /// size. One circle sets every curve on the panel (the rail's ends are this plus
    /// the band beside a ring, and the card's corners are this), so the shapes read
    /// as one family. It also sits where the card's padding puts it: 18pt round a bar
    /// whose ends are 3pt round.
    static var cornerRadius: CGFloat { (DockLayout.ringDiameter + DockLayout.ringLineWidth) / 2 }

    static var pointerWidth: CGFloat { 20 * PanelMetrics.scale }
    static var pointerHeight: CGFloat { 40 * PanelMetrics.scale }
    /// Gap between the pointer's tip and the dock rail.
    static var horizontalGap: CGFloat { 8 * PanelMetrics.scale }

    static var contentSpacing: CGFloat { 14 * PanelMetrics.scale }
    static var rowInternalSpacing: CGFloat { 7 * PanelMetrics.scale }
    /// Taller segmented, so its ticks read as ticks (`UsageBarStyle`).
    static var progressBarHeight: CGFloat {
        (PanelMetrics.usageBarStyle == .segmented ? UsageBar.segmentedHeight : UsageBar.continuousHeight)
            * PanelMetrics.scale
    }
    static var headerHeight: CGFloat { 19 * PanelMetrics.scale }

    // Type scales with everything else. It once did not: the card's *width* followed
    // `PanelMetrics` while fonts were constants, so at Small a 205pt card truncated
    // its own title and at Large a 305pt card looked half empty. The line-height
    // budgets above are scaled, which is what makes these ratios hold.
    static var titleFontSize: CGFloat { 14 * PanelMetrics.scale }
    static var rowFontSize: CGFloat { 11.5 * PanelMetrics.scale }
    static var messageFontSize: CGFloat { 12 * PanelMetrics.scale }
    static var footnoteFontSize: CGFloat { 11 * PanelMetrics.scale }
    static var headerIconSize: CGFloat { 16 * PanelMetrics.scale }
    static var rowTextLineHeight: CGFloat { 14 * PanelMetrics.scale }

    static var rowHeight: CGFloat {
        rowTextLineHeight + rowInternalSpacing + progressBarHeight + rowInternalSpacing + rowTextLineHeight
            // The forecast is a fourth line under every limit, and the panel's frame is
            // worked out from this before SwiftUI lays out. Left out, a top-docked card with
            // five limits ran 84pt past the window and was sliced flat.
            + (PanelMetrics.showsForecast ? rowInternalSpacing + rowTextLineHeight : 0)
            + (PanelMetrics.showsDetailedCard ? rowInternalSpacing + rowTextLineHeight : 0)
    }

    /// Starting guess for the card's height, for the first layout pass only;
    /// `FloatingUsagePanelView` then measures it (`cardHeight`).
    static var estimatedHeight: CGFloat { height(forWindows: 2) }

    /// Room the panel has to leave for the tallest card it might have to show.
    ///
    /// The panel's frame is fixed, and a card taller than it gets sliced off
    /// square against the window's edge — which looks like a rendering bug,
    /// not like a card that didn't fit. Providers report a variable number of
    /// limits (Codex adds one group per model with its own limits), so this
    /// budgets for more than are on screen today. Codex also adds the reset
    /// intel block; that height is in the budget before any card opens, so
    /// opening one does not resize the window. The reset-card row is the
    /// count and, when a card expires, a second line. Codex, Zhipu and z.ai
    /// each draw at most one. The explanation and the use controls open in a
    /// panel that stays inside the card, so they do not add a row and the
    /// button is not clipped. A card taller than this keeps the height and
    /// scrolls under its header.
    static var maximumHeight: CGFloat {
        height(forWindows: 6, footnote: true) + codexResetCardHeight + codexIntelHeight
    }

    /// One reset-card row: the title, and the expiry line under it. Codex,
    /// Zhipu and z.ai each draw at most this one row. Budgeted whether or
    /// not a switch is on and whether or not a card has an expiry, because
    /// the frame is one size for every card. The mark's panel is an overlay
    /// and adds nothing here.
    static var codexResetCardHeight: CGFloat {
        contentSpacing + rowTextLineHeight * 2
    }

    /// Title row, the local bound (may wrap), and the latest announcement
    /// (one line of relative time, then a type-and-clock line that may wrap).
    /// The countdown shares the title row — on the right, as Last reset
    /// places its relative time — and that row may take two lines when the
    /// countdown wraps. With no countdown, confidence or "no prediction yet"
    /// may wrap inside the same two lines. The bound and the type line may
    /// each take two lines. The budget is that tall case — a watch and a
    /// latest announcement together — even when a given card draws fewer of
    /// them. Account reset cards are the opt-in row above this block
    /// (`codexResetCardHeight`), not a line here. The relative time stays on
    /// one line. The type's explanation is a tooltip on those words, not
    /// another row and not an icon. The link to the site and the help mark
    /// sit on the title row, so neither adds a row of its own. The event
    /// note is an overlay on that mark, not a line and not a system tooltip
    /// — unfolding it does not change this height.
    static var codexIntelHeight: CGFloat {
        contentSpacing
            + rowTextLineHeight * 2
            + rowInternalSpacing + rowTextLineHeight * 2
            + rowInternalSpacing + rowTextLineHeight
            + rowInternalSpacing + rowTextLineHeight * 2
    }

    /// How far a long card's scrolled rows fade under its header. Taken out of
    /// `contentSpacing`, so it must stay smaller than that.
    static var topFade: CGFloat { 8 * PanelMetrics.scale }

    /// The card budget on a display: `maximumHeight`, or less on a screen too
    /// short to leave a quarter of it clear around the card.
    static func screenHeightLimit(in visible: CGRect) -> CGFloat {
        min(max(visible.height, 0) * 0.75, maximumHeight)
    }

    static func height(forWindows count: Int, footnote: Bool = false) -> CGFloat {
        let detailed = PanelMetrics.showsDetailedCard
        return padding * 2
            + headerHeight
            + (detailed ? headerLineSpacing + footnoteHeight : 0)
            + CGFloat(count) * (contentSpacing + rowHeight)
            + (footnote ? contentSpacing + footnoteHeight : 0)
            // Budgeted whether or not this account has a history to show:
            // the frame is one size for every card.
            + (detailed ? contentSpacing + activityHeight : 0)
    }

    static var headerLineSpacing: CGFloat { 4 * PanelMetrics.scale }

    static var activitySpacing: CGFloat { 10 * PanelMetrics.scale }
    static var figureLabelHeight: CGFloat { 13 * PanelMetrics.scale }
    static var figureValueHeight: CGFloat { 17 * PanelMetrics.scale }
    static var figureFontSize: CGFloat { 14 * PanelMetrics.scale }
    static var figuresHeight: CGFloat { unpricedFiguresHeight + 2 * PanelMetrics.scale + figureLabelHeight }
    static var unpricedFiguresHeight: CGFloat { figureLabelHeight + 2 * PanelMetrics.scale + figureValueHeight }
    static var chartHeight: CGFloat { 30 * PanelMetrics.scale }

    /// How many of an extension's metrics may draw their series on the card (issue
    /// #80). A trend is a limit row's height, so four beside a few limits would run
    /// past `maximumHeight`; the rest show their figure alone, and Settings draws
    /// every series.
    static var metricTrendLimit: Int { 2 }

    /// The whole activity section: rule, heading, figures, chart, top model, cache
    /// hit rate, the prompt cache's lapse and the line saying whose figures they are.
    /// Each part is drawn at the height named here, so budget and drawing cannot
    /// drift; the last line is drawn only for an account's own or charged figures,
    /// and this Mac's records leave its height unused.
    static var activityHeight: CGFloat {
        1
            + activitySpacing + figureLabelHeight
            + activitySpacing + figuresHeight
            + activitySpacing + chartHeight
            + activitySpacing + rowTextLineHeight
            + activitySpacing + rowTextLineHeight
            // The prompt cache's line, and under it (with several conversations) the name of
            // the one about to lapse. Codex's last step takes the same place.
            + activitySpacing + rowTextLineHeight + promptCacheNameHeight
            + activitySpacing + footnoteHeight
    }

    /// The conversation's name under the prompt cache's line, budgeted always because
    /// the frame is one size for every card.
    static var promptCacheNameHeight: CGFloat { 2 * PanelMetrics.scale + footnoteHeight }

    static var footnoteHeight: CGFloat { 13 * PanelMetrics.scale }
}

struct UsageDetailCard: View {
    var usesGlass: Bool = false
    let usage: ProviderUsage
    /// What this account is called: the provider's own name for the first account,
    /// the user's label for the rest. Two subscriptions to one plan are told apart by
    /// nothing else.
    var title: String?
    /// The screen edge the panel is docked against; the pointer goes on the side
    /// facing the rail.
    let edge: PanelEdge
    var showsRemaining: Bool = false
    var showsForecast: Bool = false
    /// How close the countdown has to be before it states a time.
    var exhaustionHorizon: TimeInterval = 6 * 3600
    /// The quieter line past that horizon, when the pace still loses to the reset.
    var exhaustionSoftHint: Bool = true
    /// The sentence that names the time before the next reset.
    var exhaustionBeforeReset: Bool = true
    /// Put the allowance in its own unit beside each row's name, where the
    /// provider states one (`UsageWindow.amounts`; Qoder's credits, #88).
    var showsAmounts: Bool = false
    /// Codex's reset cards, when its switch is on and it has been asked.
    /// Nil draws no row at all.
    var resetCredits: CodexResetCredits?
    /// Zhipu or z.ai reset cards, after that provider's Reset cards switch.
    /// Nil draws no row. A list whose kinds are both empty also draws none.
    var zhipuResetCards: ZhipuResetInventory? = nil
    /// Confirmed use. Nil draws the count and no button.
    var redeemCodex: (() async -> ResetCardRedeemReport)? = nil
    var redeemZhipu: ((ZhipuResetKind, String) async -> ResetCardRedeemReport)? = nil
    /// What this account's card shows beyond its limits, as chosen in
    /// Settings (`AppSettings.cardParts(for:)`).
    var parts: Set<CardPart> = []
    /// What this Mac's records say about the account, for the detailed card.
    /// Nil draws no section: Token spend is off, or this account keeps no
    /// records here.
    var spend: Spend?
    /// Qoder's last 31 days in credits, from the account's records, for the
    /// detailed card. Nil draws nothing — not asked yet, or not read whole.
    var qoderCredits: QoderCreditDays?
    /// When each live session's prompt cache lapses, where the logs say. The
    /// card names the soonest; Settings lists them all.
    var promptCache: PromptCacheReading?
    /// Codex's last timed model call on this Mac (#126), drawn where Claude
    /// Code's prompt cache goes. Nil draws no row.
    var lastStep: AgentActivity.Step? = nil
    /// Windows whose current cycle was seen spent off this Mac
    /// (`ElsewhereWatch`), which take no value estimate.
    var usedElsewhere: Set<String> = []
    /// The models each scoped limit draws on, worked out from the whole
    /// reading before a group's ring cut it down (`BudgetEstimator.modelFilters`).
    var valueModels: [String: ModelFilter] = [:]
    /// Where the pointer's tip sits along the side facing the rail, from the card's
    /// top or leading edge. The panel's edges push the card around
    /// (`FloatingUsagePanelView.cardPadding`), so it is placed independently to keep
    /// aiming at the selected ring.
    let pointerCenter: CGFloat
    /// The panel is never key, so the menu-bar extras are a hunt. Open and
    /// Quit ride the card header and take no extra height. Open shows the
    /// main window on the pane last shown.
    var openSettings: (() -> Void)? = nil
    /// Token spend summary. Shown only while reading is on, and only as a
    /// click: hovering a ring still opens this card.
    var showsTokenSpend = false
    var openTokenSpend: (() -> Void)? = nil
    /// The button's screen rect, so a click on it can toggle the summary
    /// instead of counting as a click outside that window.
    var onTokenSpendFrame: ((CGRect) -> Void)? = nil
    /// Each header control's rectangle in window coordinates. The panel's
    /// `sendEvent` is what acts on a press inside one: this panel never
    /// becomes key, and a view under the symbol was dropping the click.
    var onHeaderFrame: ((CardHeaderControl, CGRect) -> Void)? = nil
    /// Codex Resets' public status. Nil until a fetch or the disk cache lands.
    /// The prediction row still says there is no prediction rather than
    /// leaving a hole. A latest announcement is a separate row under that.
    ///
    /// A snapshot. The open card does not keep this: see `codexResets`.
    var resetAnnouncement: CodexResetStatus? = nil
    /// The store the open card reads, so a `latest` that arrives after the
    /// card is up still draws the row. Nil in previews, which pass
    /// `codexReset` instead.
    var resetStore: UsageStore? = nil
    /// The event note, drawn over the prediction. A system tooltip does not
    /// appear on this panel. Kept out of the layout: showing it must not move
    /// the mark or grow the card, or the pointer's own enter and exit would
    /// chase each other.
    @State private var predictionNoteVisible = false
    /// The first click only asks. Confirm is what sends.
    @State private var resetPrompt = ResetCardPrompt.idle
    /// Which coupon's detail is open. The explanation and Use stay in that panel.
    /// The panel is placed inside the card, so it is not clipped and the
    /// next row cannot cover the button. A click outside the panel closes it.
    @State private var openCoupon: ResetCouponSlot?
    /// The open detail and its mark, in screen coordinates, so a click
    /// elsewhere can be told from a click on the panel.
    @State private var couponDetailScreen = CGRect.null
    @State private var couponMarkScreen = CGRect.null
    /// The prediction note and its mark, same rule as the coupon panel.
    @State private var noteDetailScreen = CGRect.null
    @State private var noteMarkScreen = CGRect.null
    /// Bumped when a click outside the prediction note puts it away.
    @State private var noteDismiss = 0
    /// Each coupon row, in the card body's coordinates.
    @State private var couponFrames: [ResetCouponSlot: CGRect] = [:]
    /// The card body's height, the space the detail has to stay inside.
    @State private var cardBodyHeight: CGFloat = 0
    /// The detail's own height, measured once it is open.
    @State private var couponPanelHeight: CGFloat = 72
    @State private var resetReport: ResetCardRedeemReport?
    @State private var resetBusy = false
    /// Height of the Predicted reset title row, so the note starts under it
    /// whether the countdown stayed on one line or wrapped beside the title.
    @State private var predictionHeaderHeight: CGFloat = DetailCardLayout.rowTextLineHeight

    /// Where Red alert turns red, so the card's bars agree with the rail's rings.
    @Environment(\.usageWarningThreshold) private var warningThreshold
    /// The colour language, so the bars agree with the rings.
    @Environment(\.ringColourScheme) private var ringColourScheme

    /// Available screen height, pointer included; without a placement limit the body
    /// must fit the fixed panel's card budget.
    var maxHeight: CGFloat?
    /// The header's and the details' measured heights, for the account they
    /// were measured on. The card is one view across every account, so a
    /// height measured on the last one must not lay out the next.
    @State private var measured = MeasuredHeights()

    var body: some View {
        bounded
        .padding(Self.pointerSide(for: edge), pointerLength)
        // **Inside the card, never ahead of it.** Switching between cards of different
        // heights keeps this one view and swaps its rows: the outline grows on the
        // panel's spring but a row the new card adds is laid out at its final place at
        // once, outside a card that has not reached it (the text arriving before the
        // card). Masked to the same outline, the card uncovers it as it grows. The
        // content only: the surface keeps its own edge, where glass draws a rim this
        // would cut.
        .mask { bubble }
        // The card follows the rail's surface: a glass capsule beside a black card reads
        // as two components.
        .background(LiquidBubbleSurface(bubble: bubble, usesGlass: usesGlass))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String.localized("\(title ?? usage.provider.displayName) usage details"))
        .background { detailDismissMonitor }
        .onChange(of: openCoupon) { _, slot in
            if slot == nil {
                couponDetailScreen = .null
                couponMarkScreen = .null
            }
        }
        .onChange(of: predictionNoteVisible) { _, shown in
            if !shown { noteDetailScreen = .null }
        }
    }

    /// Installed only while a coupon panel or the prediction note is open.
    /// A press outside that panel closes it. The press is not swallowed.
    @ViewBuilder
    private var detailDismissMonitor: some View {
        if openCoupon != nil || predictionNoteVisible {
            InCardOutsideMonitor { considerOutsideClick($0) }
        }
    }

    /// Closes whichever open panel the press missed. A press on the panel
    /// or on the mark that opened it leaves that panel up.
    private func considerOutsideClick(_ point: CGPoint) {
        if openCoupon != nil,
           InCardDetailDismiss.shouldDismiss(point: point, detail: couponDetailScreen, mark: couponMarkScreen) {
            dismissCouponDetail()
        }
        if predictionNoteVisible,
           InCardDetailDismiss.shouldDismiss(point: point, detail: noteDetailScreen, mark: noteMarkScreen) {
            noteDismiss += 1
        }
    }

    /// Puts the coupon panel away. A confirm that has not been sent is
    /// dropped with it, so the next open starts at the date and Use.
    private func dismissCouponDetail() {
        if resetPrompt != .idle { applyReset(.cancel) }
        openCoupon = nil
    }

    private struct MeasuredHeights {
        var account = ""
        var summary: CGFloat?
        var details: CGFloat?
    }

    private struct Measurement: Equatable {
        let account: String
        let height: CGFloat
    }

    private func record(_ measurement: Measurement, summary: Bool) {
        if measured.account != measurement.account {
            measured = MeasuredHeights(account: measurement.account)
        }
        if summary { measured.summary = measurement.height } else { measured.details = measurement.height }
    }

    private var current: MeasuredHeights {
        measured.account == usage.account.id ? measured : MeasuredHeights(account: usage.account.id)
    }

    private var viewport: DetailCardViewport {
        let summary = current.summary ?? (DetailCardLayout.headerHeight
            + (parts.contains(.updated) ? DetailCardLayout.headerLineSpacing + DetailCardLayout.footnoteHeight : 0))
        let rows = CGFloat(max(usage.windows.count, 1))
        let details = current.details
            ?? rows * DetailCardLayout.rowHeight + (rows - 1) * DetailCardLayout.contentSpacing
        return DetailCardViewport(
            limit: DetailCardViewport.bodyLimit(
                maxHeight: maxHeight, fallbackHeight: DetailCardLayout.maximumHeight,
                pointerHeight: edge.isVertical ? 0 : DetailCardLayout.pointerWidth),
            summary: summary,
            details: details,
            spacing: DetailCardLayout.contentSpacing, padding: DetailCardLayout.padding,
            minimumDetailHeight: DetailCardLayout.rowHeight,
            fade: DetailCardLayout.topFade
        )
    }

    private static let scrollTop = "detail-card-top"

    /// Always bounded by the fixed window. Short cards keep their natural height; a
    /// long card keeps its header and scrolls the rest with no scroller, the rows
    /// fading into the card's foot so each keeps the full width. Only an unusually
    /// small placement scrolls the header too.
    ///
    /// **One scroll view across accounts, scrolled back to the top on a new one.**
    /// Giving it the account as identity replaced the whole view inside the card's
    /// spring and the two accounts' rows cross-faded over each other.
    private var bounded: some View {
        let layout = viewport
        return ScrollViewReader { proxy in
            Group {
                if layout.fixesSummary {
                    VStack(alignment: .leading, spacing: layout.stackSpacing) {
                        measuredSummary
                        ScrollView(.vertical) {
                            measuredDetails
                                .padding(.top, layout.topFade)
                                .padding(.bottom, layout.bottomFade)
                                .id(Self.scrollTop)
                        }
                        .scrollIndicators(.never)
                        .defaultScrollAnchor(.top)
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollDisabled(!layout.scrolls)
                        .mask { Self.fadeMask(top: layout.topFade, bottom: layout.bottomFade) }
                        .frame(height: layout.scrollHeight)
                    }
                    .padding([.horizontal, .top], DetailCardLayout.padding)
                    .padding(.bottom, layout.bottomPadding)
                    .frame(width: DetailCardLayout.width, height: layout.height, alignment: .topLeading)
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: DetailCardLayout.contentSpacing) {
                            measuredSummary
                            measuredDetails
                        }
                        .padding(DetailCardLayout.padding)
                        .id(Self.scrollTop)
                    }
                    .scrollIndicators(.never)
                    .defaultScrollAnchor(.top)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: DetailCardLayout.width, height: layout.height)
                }
            }
            .onChange(of: usage.account.id) {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { proxy.scrollTo(Self.scrollTop, anchor: .top) }
            }
        }
    }

    /// The exhaustion line for one window, or nil when the forecast is off
    /// or this window is not the one it speaks for.
    private func forecastLine(for window: UsageWindow) -> BurnRate.CardLine? {
        BurnRate.forecastLine(
            for: window,
            among: usage.windows,
            showsForecast: showsForecast,
            horizon: exhaustionHorizon,
            softHint: exhaustionSoftHint,
            beforeReset: exhaustionBeforeReset
        )
    }

    private static func fadeMask(top: CGFloat, bottom: CGFloat) -> some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
        }
    }

    private var measuredSummary: some View {
        header
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.onChange(of: Measurement(account: usage.account.id, height: proxy.size.height),
                                     initial: true) { _, measurement in
                    record(measurement, summary: true)
                }
            })
    }

    private var measuredDetails: some View {
        details
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.onChange(of: Measurement(account: usage.account.id, height: proxy.size.height),
                                     initial: true) { _, measurement in
                    record(measurement, summary: false)
                }
            })
    }

    private func quotaRow(_ window: UsageWindow) -> some View {
        ProgressMetricRow(
            title: window.name,
            resetDescription: Self.resetText(window),
            progress: showsRemaining ? window.remainingFraction : window.usedFraction,
            accent: window.tint(warningAt: warningThreshold, scheme: ringColourScheme),
            percentageText: window.percentText(remaining: showsRemaining),
            isSpent: UsageTint.isSpent(window),
            showsRemaining: showsRemaining,
            // The weekly limit, or the longest other limit, including the
            // sentence that a light window is expected to last when the
            // service did not state a length. A shorter window that states a
            // length writes a time under its own row when that pace runs out
            // before its reset, and stays quiet when it will last.
            forecast: forecastLine(for: window),
            value: valueText(window),
            amount: showsAmounts || window.amounts?.currency != nil
                ? Self.amountText(window, remaining: showsRemaining) : nil
        )
        .transition(Self.rowTransition)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.contentSpacing) {
            ForEach(usage.windows) { window in
                quotaRow(window)
            }

            // **A card with only a title in it reads as a card that failed to
            // load.** Every provider until DeepSeek reported at least one
            // limit, so an empty body could only mean an unavailable reading
            // and the message below covered it. DeepSeek on "balance only"
            // reports money and no limits *by design*, and the money is then
            // the whole reading — so it is what the card says.
            // The count Codex reported, or that it reported none — never one
            // Pulse worked out. The soonest expiry sits on the row and ticks
            // with the card, since that decides whether to spend one now
            // (issue #67). This is the only inventory row. The public Codex
            // Resets block below does not repeat the count.
            if let resetCredits {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    resetCoupon(ResetCouponLine.codex(
                        resetCredits, canRedeem: redeemCodex != nil, now: context.date
                    ))
                }
            }
            // Both kinds on one row. The soonest expiry sits under the count
            // and ticks with the card. A kind with none is left out; both
            // at zero leave the row off. The mark explains each kind and
            // lists Use for the kinds that still have a card.
            if let zhipuResetCards,
               ResetCouponLine.zhipu(zhipuResetCards, canRedeem: redeemZhipu != nil) != nil {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    if let line = ResetCouponLine.zhipu(
                        zhipuResetCards, canRedeem: redeemZhipu != nil, now: context.date
                    ) {
                        resetCoupon(line)
                    }
                }
            }
            if let resetReport, resetPrompt == .idle {
                Text(verbatim: resetReport.message)
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // An extension may report limits and money both; the ring draws one, so the
            // card keeps the money in view either way.
            if usage.windows.isEmpty || usage.account.provider == .pulseExtension,
               let balance = usage.creditBalance {
                ValueRow(title: String.localized("Credit balance"), value: balance)
            }

            // An extension's figures that are not limits, in its own words and units (issue
            // #80), with the series under the first few that carry one.
            ForEach(usage.metrics) { metric in
                MetricRow(metric: metric, showsTrend: trendedMetrics.contains(metric.id))
                    .transition(Self.rowTransition)
            }

            // The same rule for the other empty body: a reading that says nothing still has
            // to say *that*.
            if saysNothing {
                Text(ProviderUsage.Unavailability.noLimitsReported.message)
                    .font(.system(size: DetailCardLayout.messageFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if case .unavailable(let reason) = usage.state {
                Text(reason.message)
                    .font(.system(size: DetailCardLayout.messageFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if resetSource != nil {
                // Identity follows the announcement. The row is a branch that
                // is absent until `latest` exists, and this card is inserted
                // under the rail's reveal spring — a later value has to
                // replace the block, not hope the spring diffs it in.
                codexIntel
                    .id(CodexResetCardLines.identity(resolvedCodexReset))
                    .animation(nil, value: CodexResetCardLines.identity(resolvedCodexReset))
                    .onChange(of: CodexResetCardLines.identity(resolvedCodexReset)) { _, _ in
                        predictionNoteVisible = false
                    }
            }

            if let footnote {
                Text(footnote)
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.4))
            }

            if !parts.isDisjoint(with: CardPart.history), let spend {
                ActivitySection(spend: spend, provider: usage.provider, parts: parts, promptCache: promptCache, lastStep: lastStep)
                    .transition(Self.rowTransition)
            }
            if !parts.isDisjoint(with: [.figures, .chart]), let qoderCredits {
                QoderCreditSection(credits: qoderCredits)
                    .transition(Self.rowTransition)
            }
        }
        .coordinateSpace(name: "detailCardBody")
        .onPreferenceChange(CouponRowFrameKey.self) { couponFrames = $0 }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { cardBodyHeight = proxy.size.height }
                    .onChange(of: proxy.size.height) { _, height in cardBodyHeight = height }
            }
        }
        .overlay(alignment: .topLeading) { couponDetailPanel }
    }

    /// The soonest available credit's expiry, with the year: a credit can last past
    /// New Year and a misread date gets wasted. Nil when there is none to spend or
    /// Codex gave no date.
    static func resetCreditExpiryText(_ credits: CodexResetCredits) -> String? {
        guard case .available(let count, let expiry?) = credits, count > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate("yMMMdjmm")
        return formatter.string(from: expiry)
    }

    /// "Next expires in …", or nil once that instant has passed. The reset-card
    /// row prints this under the count. A missing date adds no line.
    static func nextExpiryText(until expires: Date, now: Date) -> String? {
        guard expires > now, let remaining = remainingFormatter.string(from: now, to: expires) else { return nil }
        return .localized("Next expires in \(remaining)")
    }

    private static var remainingFormatter: DateComponentsFormatter {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        formatter.calendar = {
            var calendar = Calendar.current
            calendar.locale = LocalizationSource.locale
            return calendar
        }()
        return formatter
    }

    static func resetCreditsText(_ credits: CodexResetCredits) -> String {
        switch credits {
        case .available(let count, _):
            availableCountText(count)
        case .unreported:
            // A missing block, or a helper that did not answer, is not a
            // count of zero. None is reserved for a reported zero.
            .localized("Couldn't read")
        case .codexMissing:
            .localized("codex not found")
        }
    }

    static func availableCountText(_ count: Int) -> String {
        if count == 0 { return .localized("None") }
        return count == 1 ? .localized("1 available") : .localized("\("\(count)") available")
    }

    /// The first click records the ask. Confirm is the only action that sends.
    private func applyReset(_ action: ResetCardPrompt.Action) {
        let stepped = ResetCardPrompt.step(resetPrompt, action)
        resetPrompt = stepped.prompt
        guard let send = stepped.send, !resetBusy else { return }
        resetReport = nil
        resetBusy = true
        Task {
            let report: ResetCardRedeemReport
            switch send {
            case .codex:
                report = await redeemCodex?() ?? .failed
            case .zhipu(let kind, let cardID):
                report = await redeemZhipu?(kind, cardID) ?? .failed
            }
            resetReport = report
            resetBusy = false
            openCoupon = nil
        }
    }

    /// Title and count on the card, with the soonest expiry under them when
    /// a card has a date. The mark opens the explanation and Use. Use is a
    /// button. The first click still only asks.
    private func resetCoupon(_ line: ResetCouponLine) -> some View {
        let open = openCoupon == line.slot
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: line.title)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if line.hasDetail {
                    ResetCouponDetailMark(open: open) {
                        if open {
                            openCoupon = nil
                            if isConfirming(line) { applyReset(.cancel) }
                        } else {
                            openCoupon = line.slot
                        }
                    }
                    .background {
                        if open {
                            ScreenRectReporter(outset: 0) { couponMarkScreen = $0 }
                        }
                    }
                }
                Spacer(minLength: 4)
                Text(verbatim: line.count)
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            if let note = line.rowNote, !note.isEmpty {
                Text(verbatim: note)
                    .foregroundStyle(.primary.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: CouponRowFrameKey.self,
                    value: [line.slot: proxy.frame(in: .named("detailCardBody"))]
                )
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// The explanation and the use button, inside the card. Zhipu lists one
    /// Use button per kind that still has a card. A clear inset holds the
    /// space above it and does not take the click, so the mark and the header
    /// stay usable. The panel does not change the card's height.
    @ViewBuilder
    private var couponDetailPanel: some View {
        if let slot = openCoupon,
           let line = couponLine(slot),
           let row = couponFrames[slot],
           row.height > 1,
           cardBodyHeight > 1 {
            let top = ResetCouponDetailPlacement.originY(
                rowMinY: row.minY,
                rowMaxY: row.maxY,
                panelHeight: couponPanelHeight,
                contentHeight: cardBodyHeight
            )
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: top)
                    .allowsHitTesting(false)
                resetCouponDetail(line)
                    .background {
                        ScreenRectReporter(outset: 0) { couponDetailScreen = $0 }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .background {
                        GeometryReader { proxy in
                            Color.clear
                                .onAppear { couponPanelHeight = proxy.size.height }
                                .onChange(of: proxy.size.height) { _, height in
                                    if height > 1 { couponPanelHeight = height }
                                }
                        }
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func couponLine(_ slot: ResetCouponSlot) -> ResetCouponLine? {
        switch slot {
        case .codex:
            resetCredits.map { ResetCouponLine.codex($0, canRedeem: redeemCodex != nil) }
        case .zhipu:
            zhipuResetCards.flatMap { ResetCouponLine.zhipu($0, canRedeem: redeemZhipu != nil) }
        }
    }

    private func isConfirming(_ line: ResetCouponLine) -> Bool {
        switch (resetPrompt, line.slot) {
        case (.confirmingCodex, .codex):
            true
        case (.confirmingZhipu, .zhipu):
            true
        default:
            false
        }
    }

    /// The question and effect for the confirm that is open, or nil when
    /// this row is not the one being confirmed.
    private func confirmingCopy(_ line: ResetCouponLine) -> (question: String, detail: String)? {
        switch (resetPrompt, line.slot) {
        case (.confirmingCodex, .codex):
            guard let question = line.question, let detail = line.detail else { return nil }
            return (question, detail)
        case (.confirmingZhipu(let kind, let cardID), .zhipu):
            guard let choice = line.choices.first(where: { choice in
                guard case .askZhipu(let choiceKind, let id) = choice.ask else { return false }
                return choiceKind == kind && id == cardID
            }) else { return nil }
            return (choice.question, choice.detail)
        default:
            return nil
        }
    }

    @ViewBuilder
    private func resetCouponDetail(_ line: ResetCouponLine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let help = line.help, !help.isEmpty {
                Text(verbatim: help)
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let expiry = line.expiry {
                Text(verbatim: expiry)
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let copy = confirmingCopy(line) {
                Text(verbatim: copy.question)
                    .font(.system(size: DetailCardLayout.rowFontSize, weight: .medium, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: copy.detail)
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ResetCouponButton(title: String.localized("Cancel"), prominent: false, enabled: !resetBusy) {
                        applyReset(.cancel)
                    }
                    ResetCouponButton(title: String.localized("Use this card"), prominent: true, enabled: !resetBusy) {
                        applyReset(.confirm)
                    }
                }
            } else if !line.choices.isEmpty {
                ForEach(line.choices) { choice in
                    ResetCouponButton(title: choice.title, prominent: true, enabled: !resetBusy) {
                        resetReport = nil
                        applyReset(choice.ask)
                    }
                }
            } else if let title = line.useTitle, let ask = line.ask {
                ResetCouponButton(title: title, prominent: true, enabled: !resetBusy) {
                    resetReport = nil
                    applyReset(ask)
                }
            }
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .allowsHitTesting(true)
    }

    /// "5h ×2 · Weekly ×1", leaving out a kind with none. Nil when both are
    /// empty, which is the same as drawing no row.
    static func zhipuAvailabilityText(_ inventory: ZhipuResetInventory) -> String? {
        let parts = [ZhipuResetKind.fiveHourCard, .weeklyCard].compactMap { kind -> String? in
            let count = inventory.cards(for: kind).count
            guard count > 0 else { return nil }
            return zhipuKindCount(kind, count: count)
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    /// The menu's one line: the compact counts, then the soonest absolute date
    /// that is still ahead. Nil when both kinds are empty.
    static func zhipuSummary(_ inventory: ZhipuResetInventory, now: Date = Date()) -> String? {
        guard let counts = zhipuAvailabilityText(inventory) else { return nil }
        guard let soonest = inventory.soonestCard(after: now) else { return counts }
        return [counts, expiryText(soonest.expiresAt)].joined(separator: " · ")
    }

    static func zhipuKindCount(_ kind: ZhipuResetKind, count: Int) -> String {
        let figure = "\(count)"
        switch kind {
        case .fiveHourCard: return String.localized("5h ×\(figure)")
        case .weeklyCard: return String.localized("Weekly ×\(figure)")
        }
    }

    static func zhipuUseTitle(_ kind: ZhipuResetKind) -> String {
        switch kind {
        case .fiveHourCard: String.localized("Use a 5-hour reset card")
        case .weeklyCard: String.localized("Use a weekly reset card")
        }
    }

    static func zhipuQuestion(_ kind: ZhipuResetKind) -> String {
        switch kind {
        case .fiveHourCard: String.localized("Use one 5-hour reset card?")
        case .weeklyCard: String.localized("Use one weekly reset card?")
        }
    }

    static func zhipuDetail(_ kind: ZhipuResetKind) -> String {
        switch kind {
        case .fiveHourCard:
            String.localized("The 5-hour quota returns to full, and its next reset is counted from now.")
        case .weeklyCard:
            String.localized("The weekly quota returns to full. The 5-hour quota returns with it, and both reset times are counted from now.")
        }
    }

    static func expiryText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate("yMMMdjmm")
        return formatter.string(from: date)
    }

    /// A limit the next card has and this one did not waits for the card to
    /// grow, then settles in; one it loses leaves at once.
    ///
    /// Arriving with the outline instead — the default — put the row at its
    /// final place on the first frame, so it either stood outside a card that
    /// had not reached it yet or, masked, was wiped on by the card's edge. Both
    /// read as a row popping in. A short wait lets the outline get ahead of
    /// it, so it is a card that grew, and then filled.
    ///
    /// **Short, because the rail is swept.** Sweeping the rings switches cards every
    /// tenth of a second and each switch restarts this. At 0.14s + 0.22s the card
    /// spent most of a sweep empty; 0.06s + 0.14s still trails the outline and is
    /// done before the next ring.
    private static var rowTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity
                .combined(with: .offset(y: -6))
                .animation(.easeOut(duration: 0.14).delay(0.06)),
            removal: .opacity.animation(.easeOut(duration: 0.06))
        )
    }

    private var pointerLength: CGFloat {
        edge.isVertical ? DetailCardLayout.pointerWidth
            : min(DetailCardLayout.pointerWidth, max(maxHeight ?? DetailCardLayout.pointerWidth, 0))
    }

    private var bubble: UsageBubbleShape {
        UsageBubbleShape(
            edge: edge,
            pointerCenter: pointerCenter,
            cornerRadius: DetailCardLayout.cornerRadius,
            pointerWidth: pointerLength,
            pointerHeight: DetailCardLayout.pointerHeight
        )
    }

    private static func pointerSide(for edge: PanelEdge) -> Edge.Set {
        switch edge {
        case .left: .leading
        case .right: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }

    private var trendedMetrics: Set<String> {
        Set(usage.metrics.filter(\.hasTrend).prefix(DetailCardLayout.metricTrendLimit).map(\.id))
    }

    /// Whether the body would otherwise be only the header. An unavailable reading is
    /// excluded: its own message says something better (which route failed, what to
    /// sign in to).
    private var saysNothing: Bool {
        guard usage.windows.isEmpty, usage.creditBalance == nil else { return false }
        if case .unavailable = usage.state { return false }
        return true
    }

    /// A line under the limits on how far to trust them: Claude Code's figures refresh
    /// only while a session runs, so an old reading must say so.
    private var footnote: String? {
        switch usage.state {
        case .live, .unavailable:
            nil
        case .stale:
            usage.observedAt.map { String.localized("As of \(Self.relative($0))") }
                ?? String.localized("Reading may be out of date")
        }
    }

    static func resetDescription(_ window: UsageWindow) -> String { resetText(window) }

    /// What a limit is worth on the detailed card: "Estimated value $220 · $101 used".
    /// The settings pane's `BudgetEstimate` from the ledger the card holds, so only
    /// where it carries money and quarter-hours (this Mac's records, never a
    /// provider's own statistics). Nil where the estimator withholds it, and for a
    /// provider that states what its limits are worth (`estimatesValue`).
    private func valueText(_ window: UsageWindow) -> String? {
        guard parts.contains(.value), Self.estimatesValue(for: usage.provider),
              case .ledger(let ledger) = spend,
              !usedElsewhere.contains(window.id),
              let estimate = BudgetEstimator.estimate(for: window, ledger: ledger, observedAt: usage.observedAt,
                                                      models: valueModels[window.id])
        else { return nil }
        return .localized("Estimated value \(BudgetEstimator.approximate(estimate.full)) · \(BudgetEstimator.approximate(estimate.spent)) used")
    }

    /// Whether a limit's worth is something to estimate at all. **Not for OpenCode
    /// Go**: its plan states every limit in money (the console's meters count
    /// micro-cents), so dividing this Mac's spend by a percentage would put a guess
    /// beside a published figure. **Nor for DeepSeek**, whose ring is a balance: money
    /// already, not a limit to price.
    nonisolated static func estimatesValue(for provider: Provider) -> Bool {
        provider != .openCodeGo && provider != .deepSeek
    }

    /// "Updated 3 min ago".
    ///
    /// Nonisolated: the glance image builds this string off the view, and a
    /// `View`'s methods are otherwise main-actor isolated.
    nonisolated static func updatedText(
        _ date: Date,
        now: Date = Date(),
        locale: Locale = LocalizationSource.locale,
        bundle: Bundle = LocalizationSource.bundle
    ) -> String {
        if now.timeIntervalSince(date) < 60 {
            return String(localized: "Updated just now", bundle: bundle)
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return String(localized: "Updated \(formatter.localizedString(for: date, relativeTo: now))", bundle: bundle)
    }

    private static func resetText(_ window: UsageWindow) -> String {
        // **Whichever happens first.** Credits lapsing before a reset hands the allowance
        // back are the thing to know; after it, the reset is.
        if let expiry = window.nextExpiry, window.resetsAt.map({ expiry.at < $0 }) ?? true {
            return expiryText(expiry)
        }

        // **The fallback may only state a length the provider stated.** `windowSeconds` is
        // sometimes a sort key, not a measurement (Cursor's billing cycle stored as a
        // flat 30 days, Kimi's rolling weekly allowance, Grok Bot's week); printing one
        // would put an unreported figure on the card. Nothing is said instead.
        guard let resets = window.resetsAt else {
            return window.reportsLength ? window.lengthText : ""
        }

        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate(
            Calendar.current.isDateInToday(resets) ? "jmm" : "MMMdjmm"
        )
        return String.localized("Resets \(formatter.string(from: resets))")
    }

    /// "其中 86 积分 10月18日 到期": the date alone unless it is today, since a pack ends
    /// at whatever minute it was granted, which is noise a week out.
    private static func expiryText(_ expiry: UsageWindow.Expiry) -> String {
        let formatter = DateFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.setLocalizedDateFormatFromTemplate(
            Calendar.current.isDateInToday(expiry.at) ? "jmm" : "MMMd"
        )
        let date = formatter.string(from: expiry.at)
        // **Several days of lots are said as several.** Naming the soonest alone said 100
        // of 400 had a deadline when all four had (issue #76): the line gives everything
        // that lapses, from the first day, and in how many lots. **Everything the row has
        // left needs no amount**: the bar already says it and the line must fit beside
        // the percentage. "Of which" only where it is part of the row.
        if expiry.coversRemainder == true {
            if let lots = expiry.lots {
                return String.localized("All expire from \(date), in \(String(lots)) lots")
            }
            return String.localized("All expire \(date)")
        }
        if let total = expiry.totalAmount {
            return String.localized("From \(date): \(expiryAmount(total)) credits expire in turn")
        }
        return String.localized("\(date): \(expiryAmount(expiry.amount)) credits expire")
    }

    /// "5,843 / 6,000": what is left of the allowance, or what is gone, out of all of
    /// it, the same way round as the percentage under it. Nil where the provider
    /// stated no remainder and the row counts what is left.
    nonisolated static func amountText(_ window: UsageWindow, remaining: Bool) -> String? {
        guard let amounts = window.amounts, amounts.limit > 0,
              let figure = remaining ? amounts.remaining : amounts.used
        else { return nil }
        if let currency = amounts.currency {
            return "\(Money.reported(max(figure, 0), code: currency)) / \(Money.reported(amounts.limit, code: currency))"
        }
        return "\(creditAmount(max(figure, 0))) / \(creditAmount(amounts.limit))"
    }

    nonisolated static func creditAmount(_ amount: Double) -> String {
        amount >= 1_000_000
            ? TokenCount.short(Int(amount))
            : amount.formatted(.number.precision(.fractionLength(0...1)).locale(LocalizationSource.locale))
    }

    /// StepFun counts in Credits of which a plan holds billions: "1,599,913,834" does
    /// not fit the slot, and the scale is the point.
    private static func expiryAmount(_ amount: Double) -> String {
        amount >= 10_000
            ? TokenCount.short(Int(amount))
            : amount.formatted(.number.precision(.fractionLength(0...1)).locale(LocalizationSource.locale))
    }

    private static func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Irregular Codex reset intel. Not the 5-hour or weekly `resetsAt` rows
    /// above, and not this login's reset cards — those are the opt-in row.
    ///
    /// The title row matches Last reset: the label, the link, and the help
    /// mark on the left, the countdown on the right. Confidence stays on
    /// that row and gives way when the countdown needs the trailing edge.
    /// The local bound is the line under it — the same two facts the site's
    /// prediction block leads with, in Last reset's rhythm. The event note
    /// is drawn over the lines under the title while the mark is held; it is
    /// not itself a line. A latest announcement is an extra row under that,
    /// including when the prediction is empty. Its type can say Reset card.
    /// That is the public announcement, not the account's inventory.
    ///
    /// The lines tick on their own. A card left open used to keep "in 22
    /// minutes" after that minute had passed, because nothing else on the
    /// card changed and the body never ran again.
    private var codexIntel: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            codexIntelBody(now: context.date)
        }
    }

    private func codexIntelBody(now: Date) -> some View {
        let lines = CodexResetCardLines.make(resolvedCodexReset, now: now)
        let prediction = lines.prediction
        return VStack(alignment: .leading, spacing: DetailCardLayout.rowInternalSpacing) {
            predictionHeader(prediction)
                .background {
                    GeometryReader { proxy in
                        Color.clear.onChange(of: proxy.size.height, initial: true) { _, height in
                            predictionHeaderHeight = height
                        }
                    }
                }

            if let bound = prediction.bound {
                Text(verbatim: bound)
                    .foregroundStyle(.primary.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
            }

            if let latest = lines.latest {
                latestAnnouncement(latest)
            }
        }
        .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
        .overlay(alignment: .top) {
            if predictionNoteVisible, let note = prediction.note {
                CodexResetNoteCallout(note: note)
                    .background {
                        ScreenRectReporter(outset: 0) { noteDetailScreen = $0 }
                    }
                    .padding(.top, predictionHeaderHeight + DetailCardLayout.rowInternalSpacing)
            }
        }
    }

    /// Label and affordances on the left, countdown on the right — the same
    /// row Last reset uses for its relative time. A countdown that does not
    /// fit wraps on that trailing edge, still inside this row; the absolute
    /// time stays on the line below. With no countdown, confidence or
    /// 「暂无预测」 keeps the trailing edge.
    private func predictionHeader(_ prediction: CodexResetCardLines.Prediction) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(localized: "Predicted reset")
                .foregroundStyle(.primary)
                .lineLimit(1)
                .layoutPriority(2)

            HStack(spacing: 2) {
                if let resetSource { ResetAnnouncementLink(source: resetSource) }
                if let note = prediction.note {
                    CodexResetNoteButton(
                        note: note,
                        visible: $predictionNoteVisible,
                        dismissCount: noteDismiss
                    )
                    .background {
                        ScreenRectReporter(outset: 0) { noteMarkScreen = $0 }
                    }
                }
            }
            .layoutPriority(2)

            if let trailing = prediction.trailing, prediction.countdown != nil {
                Text(verbatim: trailing)
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(-1)
            }

            Spacer(minLength: 8)

            if let countdown = prediction.countdown {
                predictionTypeTag(prediction)
                Text(verbatim: countdown)
                    .foregroundStyle(.primary.opacity(0.9))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            } else if let trailing = prediction.trailing {
                predictionTypeTag(prediction)
                Text(verbatim: trailing)
                    .foregroundStyle(.primary.opacity(0.9))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(1)
            } else {
                predictionTypeTag(prediction)
            }
        }
    }

    /// The scheduled type, on the same row as the countdown. Absent when
    /// the API named no type. Same weight as the type under Last reset.
    @ViewBuilder
    private func predictionTypeTag(_ prediction: CodexResetCardLines.Prediction) -> some View {
        if let typeTag = prediction.typeTag, !typeTag.isEmpty {
            Text(verbatim: typeTag)
                .foregroundStyle(.primary.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(0)
                .codexResetTooltip(prediction.typeHelp)
        }
    }

    /// The status this card draws. The store wins while the panel is
    /// showing it, because that read is what invalidates an open card.
    private var resetSource: ResetAnnouncementSource? {
        switch usage.provider {
        case .codex: .codex
        case .antigravity: .antigravity
        default: nil
        }
    }

    private var resolvedCodexReset: CodexResetStatus? {
        if let resetStore { resetStore.resetAnnouncement(for: usage.provider) }
        else { resetAnnouncement }
    }

    /// Relative time, then type and local clock. Hovering the type — not an
    /// icon, and not the clock — shows the explanation, the same `.help` the
    /// header buttons already use. This panel has no popover. VoiceOver hears
    /// that explanation as the row's hint when there is one.
    private func latestAnnouncement(_ latest: CodexResetCardLines.Latest) -> some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.rowInternalSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(localized: "Last reset")
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(latest.relative)
                    .foregroundStyle(.primary.opacity(0.9))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
            }

            latestTypeLine(latest)
                .foregroundStyle(.primary.opacity(0.55))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String.localized("Last reset"))
        .accessibilityValue(latest.spoken)
        .codexResetHint(latest.help)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Type, then the local clock. The tooltip sits on the type. Every
    /// translation of the joined line uses the same separator, so the type
    /// can be its own view and the clock stays beside it. When the pair does
    /// not fit, the clock drops to the next line — still inside the two-line
    /// budget — rather than the type being clipped to make room for an icon.
    @ViewBuilder
    private func latestTypeLine(_ latest: CodexResetCardLines.Latest) -> some View {
        let type = Text(verbatim: latest.typeLabel)
            .lineLimit(1)
            .codexResetTooltip(latest.help)
        if latest.typeLabel.isEmpty {
            Text(verbatim: latest.absolute)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .codexResetTooltip(latest.help)
        } else if latest.absolute.isEmpty {
            type
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    type
                    Text(verbatim: " · \(latest.absolute)")
                        .lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 0) {
                    type
                    Text(verbatim: latest.absolute)
                        .lineLimit(1)
                }
            }
        }
    }

    private var header: some View {
        // Another account's header replaces this one rather than cross-fading: two titles
        // of different lengths overdrawn for the fade read as a smudge. Stacked so the
        // outgoing one keeps no room in the row.
        ZStack(alignment: .leading) {
            VStack(alignment: .leading, spacing: DetailCardLayout.headerLineSpacing) {
                HStack(spacing: 6) {
                    LobeIconView(account: usage.account, size: DetailCardLayout.headerIconSize)
                        .foregroundStyle(.primary)

                    HeaderTitleText(text: String.localized("\(title ?? usage.provider.displayName) Usage"))

                    // The plan as the provider names it, when Card contents
                    // includes it. It gives way to the title, which is what
                    // says whose card this is. The icon buttons stay at the
                    // trailing edge either way.
                    if parts.contains(.plan), let plan = usage.plan, !plan.isEmpty {
                        Spacer(minLength: 4)
                        Text(verbatim: plan)
                            .lineLimit(1)
                            .minimumScaleFactor(HeaderTitleFit.minimumScale)
                            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .medium, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.5))
                    } else {
                        Spacer(minLength: 4)
                    }

                    HStack(spacing: CardHeaderMetrics.clusterSpacing) {
                        if SpendGlance.showsEntry(reading: showsTokenSpend, canOpen: openTokenSpend != nil),
                           let openTokenSpend {
                            HeaderIconButton(control: .tokenSpend, onFrame: onHeaderFrame, action: openTokenSpend)
                                .background(ScreenRectReporter { onTokenSpendFrame?($0) })
                                .onDisappear { onTokenSpendFrame?(.null) }
                        }

                        if let openSettings {
                            HeaderIconButton(control: .openApp, onFrame: onHeaderFrame, action: openSettings)
                            HeaderIconButton(control: .quit, onFrame: onHeaderFrame) {
                                NSApplication.shared.terminate(nil)
                            }
                        }
                    }
                }

                if parts.contains(.updated), case .live = usage.state, let observed = usage.observedAt {
                    Text(verbatim: Self.updatedText(observed))
                        .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.4))
                        .lineLimit(1)
                        .padding(.leading, DetailCardLayout.headerIconSize + 8)
                }
            }
            .id("\(usage.id)|\(title ?? "")")
            .transition(Self.headerTransition)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The old one gone almost at once, the new one in straight away. Waiting left the
    /// header blank for most of a sweep (see `rowTransition`); the few hundredths of
    /// overlap are not the two-titles smudge of a plain cross-fade.
    private static var headerTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.06))
        )
    }
}

private extension View {
    /// System tooltip on the reset type. Absent text adds nothing, because
    /// an empty `.help` is still a tooltip.
    @ViewBuilder
    func codexResetTooltip(_ text: String?) -> some View {
        if let text, !text.isEmpty {
            self.help(text)
        } else {
            self
        }
    }

    /// The same explanation, for VoiceOver, on the last-reset block. The
    /// type's tooltip is not in that block's accessibility tree.
    @ViewBuilder
    func codexResetHint(_ text: String?) -> some View {
        if let text, !text.isEmpty {
            self.accessibilityHint(text)
        } else {
            self
        }
    }
}

/// The event note. The panel never becomes key, and this mark is an `NSView`
/// that takes the point, so SwiftUI `.help` — a system tooltip — does not
/// appear here. Hover and click both reveal the note, drawn by the card over
/// the lines underneath. The mark claims the point so a click does not fall
/// through the panel, and it does not open the site — the arrow beside it does.
private struct CodexResetNoteButton: View {
    let note: String
    @Binding var visible: Bool
    /// Bumped when a click outside the note puts it away. The mark's own
    /// click still toggles; this only clears a pin.
    var dismissCount: Int
    @State private var hovering = false
    @State private var pinned = false
    /// Set by a click that puts the note away, so a pointer that is still
    /// inside the mark does not show it again until it leaves.
    @State private var suppressed = false

    private var label: String { String.localized("About this prediction") }

    var body: some View {
        let side = DetailCardLayout.rowTextLineHeight
        Image(systemName: "questionmark.circle")
            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .semibold))
            .foregroundStyle(.primary.opacity(hovering || pinned ? 1 : 0.75))
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .overlay {
                PointerHand(onHover: { inside in
                    hovering = inside
                    if !inside { suppressed = false }
                    publish()
                }) {
                    if pinned {
                        pinned = false
                        suppressed = true
                    } else {
                        suppressed = false
                        pinned = true
                    }
                    publish()
                }
            }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(note)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default) {
                if pinned {
                    pinned = false
                    suppressed = true
                } else {
                    suppressed = false
                    pinned = true
                }
                publish()
            }
            .onChange(of: dismissCount) { _, _ in
                // The press was outside the mark, so a hover flag left over
                // from a missed exit must not keep the note up or block the
                // next enter.
                pinned = false
                suppressed = false
                hovering = false
                publish()
            }
    }

    private func publish() {
        visible = !suppressed && (hovering || pinned)
    }
}

/// The event note, laid over the lines under the Predicted reset title. The
/// caller pads it past that title, whose countdown may wrap. It does not
/// take part in the card's height: the mark stays where it is, and a hover
/// cannot resize the card out from under the pointer.
private struct CodexResetNoteCallout: View {
    let note: String

    var body: some View {
        Text(verbatim: note)
            .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .lineLimit(6)
            .fixedSize(horizontal: false, vertical: true)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.background.opacity(0.96))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.primary.opacity(0.16), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Opens the provider’s public reset tracker. It lives on the prediction row, which is always
/// drawn, so a card with no latest announcement still has a way to the site.
/// The old credit sentence is not what this says: the arrow is the control,
/// and VoiceOver hears it as a link that opens the tracker.
private struct ResetAnnouncementLink: View {
    let source: ResetAnnouncementSource
    @State private var hovering = false

    private var label: String { String.localized("Open \(source.name)") }

    var body: some View {
        let side = DetailCardLayout.rowTextLineHeight
        Image(systemName: "arrow.up.right")
            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .semibold))
            .foregroundStyle(.primary.opacity(hovering ? 1 : 0.75))
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .overlay {
                PointerHand(onHover: { hovering = $0 }) {
                    NSWorkspace.shared.open(source.site)
                }
            }
            .help(label)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isLink)
            .accessibilityAction(.default) {
                NSWorkspace.shared.open(source.site)
            }
    }
}

/// A view's rectangle in screen coordinates, reported whenever it moves.
/// Used to tell a click on an in-card detail from a click outside it.
/// `hitTest` returns nil, so the reporter cannot swallow the press.
private struct ScreenRectReporter: NSViewRepresentable {
    /// Extra points around the view. Zero matches the view. A positive
    /// value is the slop the Token button used so an edge click still
    /// counted as the button.
    var outset: CGFloat = 6
    var onChange: (CGRect) -> Void

    func makeNSView(context: Context) -> Reporter {
        let view = Reporter()
        view.onChange = onChange
        view.outset = outset
        return view
    }

    func updateNSView(_ view: Reporter, context: Context) {
        view.onChange = onChange
        view.outset = outset
        view.publish()
    }

    final class Reporter: NSView {
        var onChange: (CGRect) -> Void = { _ in }
        var outset: CGFloat = 6

        override func layout() {
            super.layout()
            publish()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            publish()
        }

        /// Declines the press. This view only publishes the screen rectangle
        /// the summary uses for an outside click. A reporter that still
        /// hit-tests sits on the symbol and swallows the click.
        override func hitTest(_: NSPoint) -> NSView? { nil }

        func publish() {
            guard let window else {
                onChange(.null)
                return
            }
            let rect = window.convertToScreen(convert(bounds, to: nil))
            onChange(rect.insetBy(dx: -outset, dy: -outset))
        }
    }
}

/// Presses while a coupon panel or the prediction note is open.
///
/// A press outside that panel closes it. The event is returned, so the
/// mark, Use, and the rest of the card still receive it. Nothing here
/// closes a window: the Token window still closes only from its close button.
private struct InCardOutsideMonitor: NSViewRepresentable {
    var onPress: (CGPoint) -> Void

    func makeNSView(context: Context) -> Watcher {
        let view = Watcher()
        view.onPress = onPress
        return view
    }

    func updateNSView(_ view: Watcher, context: Context) {
        view.onPress = onPress
    }

    static func dismantleNSView(_ view: Watcher, coordinator: ()) {
        view.stop()
    }

    final class Watcher: NSView {
        var onPress: (CGPoint) -> Void = { _ in }
        private var local: Any?
        private var global: Any?

        /// This view only owns the monitors. A hit would sit on the card
        /// and swallow the press it is supposed to leave alone.
        override func hitTest(_: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window == nil ? stop() : start()
        }

        private func start() {
            guard local == nil else { return }
            local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
                let point = NSEvent.mouseLocation
                MainActor.assumeIsolated { self?.onPress(point) }
                return event
            }
            global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
                let point = NSEvent.mouseLocation
                MainActor.assumeIsolated { self?.onPress(point) }
            }
        }

        func stop() {
            if let local { NSEvent.removeMonitor(local) }
            local = nil
            if let global { NSEvent.removeMonitor(global) }
            global = nil
        }
    }
}

/// Token spend, Open, and Quit on the card. The same symbol weight as the
/// others: Open is `square.grid.2x2.fill`, not Blinky's own icon. The panel never
/// becomes key, so the press is taken in `FloatingPanel.sendEvent` from the
/// rectangle `ControlFrameProbe` reports. `PointerHand` remains for the
/// pointer and for VoiceOver's fallback when that rectangle is not in yet.
struct HeaderIconButton: View {
    let control: CardHeaderControl
    var onFrame: ((CardHeaderControl, CGRect) -> Void)? = nil
    let action: () -> Void
    @State private var hovering = false

    static func label(for control: CardHeaderControl) -> String {
        switch control {
        case .tokenSpend: String.localized("Token spend")
        case .openApp: String.localized("Open Blinky")
        case .quit: String.localized("Quit Blinky")
        }
    }

    /// What the button does. Drawn on hover. `.help` does not appear on this
    /// panel: the window never becomes key, and `PointerHand` is the view
    /// under the pointer.
    static func tip(for control: CardHeaderControl) -> String {
        switch control {
        case .tokenSpend: String.localized("Open the Token spend window")
        case .openApp: String.localized("Open the Blinky window")
        case .quit: String.localized("Quit Blinky")
        }
    }

    var body: some View {
        let size = DetailCardLayout.headerIconSize
        let pad = CardHeaderMetrics.hitOutset
        Image(systemName: control.symbolName)
            .font(.system(size: size * 0.9, weight: .medium))
            .foregroundStyle(.primary.opacity(hovering ? 0.95 : 0.55))
            .allowsHitTesting(false)
            .frame(width: size, height: size)
            .scaleEffect(hovering ? 1.32 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: hovering)
            .frame(width: size + pad * 2, height: size + pad * 2)
            .contentShape(Rectangle())
            .background(
                ControlFrameProbe(id: control.rawValue) { _, rect in
                    onFrame?(control, rect)
                }
            )
            .overlay {
                PointerHand(headerControl: control, onHover: { hovering = $0 }, onClick: action)
            }
            .overlay(alignment: .top) {
                if hovering {
                    Text(verbatim: Self.tip(for: control))
                        .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.thinMaterial, in: Capsule())
                        .fixedSize()
                        .offset(y: size + pad * 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onDisappear { onFrame?(control, .null) }
            .accessibilityElement()
            .accessibilityLabel(Self.tip(for: control))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(verbatim: Self.tip(for: control)), action)
    }
}

/// The provider's name on one line. It shrinks before it clips. A name that
/// still does not fit shows the full string while the pointer is on it.
/// The tip does not take a row, so the card stays inside the window.
private struct HeaderTitleText: View {
    let text: String
    @State private var available: CGFloat = 0
    @State private var ideal: CGFloat = 0
    @State private var hovering = false

    var body: some View {
        Text(verbatim: text)
            .lineLimit(1)
            .minimumScaleFactor(HeaderTitleFit.minimumScale)
            .font(.system(size: DetailCardLayout.titleFontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .layoutPriority(1)
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { available = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, width in available = width }
                }
            }
            .background {
                Text(verbatim: text)
                    .font(.system(size: DetailCardLayout.titleFontSize, weight: .semibold, design: .rounded))
                    .fixedSize()
                    .hidden()
                    .background {
                        GeometryReader { proxy in
                            Color.clear
                                .onAppear { ideal = proxy.size.width }
                                .onChange(of: proxy.size.width) { _, width in ideal = width }
                        }
                    }
            }
            .overlay {
                HeaderTitleHover { hovering = $0 }
            }
            .overlay(alignment: .bottomLeading) {
                if hovering, HeaderTitleFit.needsTooltip(idealWidth: ideal, availableWidth: available) {
                    Text(verbatim: text)
                        .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.thinMaterial, in: Capsule())
                        .fixedSize()
                        .offset(y: 16)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityLabel(text)
    }
}

/// Hover on the title. The view does not take the click. `.onHover` is
/// silent on this panel.
private struct HeaderTitleHover: NSViewRepresentable {
    var onHover: (Bool) -> Void

    func makeNSView(context: Context) -> HoverView {
        let view = HoverView()
        view.onHover = onHover
        return view
    }

    func updateNSView(_ view: HoverView, context: Context) {
        view.onHover = onHover
    }

    final class HoverView: NSView {
        var onHover: (Bool) -> Void = { _ in }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            guard trackingAreas.isEmpty else { return }
            addTrackingArea(NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self
            ))
        }

        override func mouseEntered(with event: NSEvent) { onHover(true) }
        override func mouseExited(with event: NSEvent) { onHover(false) }
    }
}

extension UsageDetailCard {
    enum Spend: Equatable {
        case reading
        case empty
        case failed
        case signedOut
        case ledger(UsageLedger)
    }
}

/// Qoder's place for the activity section (issue #88): today, 7 days and 31 days
/// in credits (used, and deducted under it) and the month day by day. The
/// account's own records, so editor and CLI alike. Drawn in `ActivitySection`'s
/// rows at its heights, so it fits the budget every card already keeps.
private struct QoderCreditSection: View {
    let credits: QoderCreditDays

    var body: some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.activitySpacing) {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 1)

            Text(localized: "Whole account")
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.5))
                .frame(height: DetailCardLayout.figureLabelHeight)

            HStack(alignment: .top, spacing: 8) {
                figure(String.localized("Today"), credits.total(overLast: 1))
                figure(String.localized("7 days"), credits.total(overLast: 7))
                figure(String.localized("31 days"), credits.total(overLast: QoderCreditDays.span))
            }
            .frame(height: DetailCardLayout.figuresHeight, alignment: .top)

            DaysChart(
                days: credits.days.map {
                    LedgerDay(date: $0.date, tokens: Int(($0.used * 100).rounded()), cost: 0,
                              unpricedTokens: 0, models: [:])
                },
                slots: QoderCreditDays.span,
                label: String.localized("Credits used per day")
            )
            .frame(height: DetailCardLayout.chartHeight)

            Text(localized: "From Qoder's usage records, in credits.")
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                .foregroundStyle(.primary.opacity(0.4))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(height: DetailCardLayout.footnoteHeight)
        }
    }

    private func figure(_ label: String, _ total: (used: Double, charged: Double)) -> some View {
        VStack(alignment: .leading, spacing: 2 * PanelMetrics.scale) {
            Text(verbatim: label)
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                .foregroundStyle(.primary.opacity(0.45))
                .frame(height: DetailCardLayout.figureLabelHeight)
            Text(verbatim: UsageDetailCard.creditAmount(total.used))
                .font(.system(size: DetailCardLayout.figureFontSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(height: DetailCardLayout.figureValueHeight)
            Text(String.localized("Charged \(UsageDetailCard.creditAmount(total.charged))"))
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary.opacity(0.45))
                .frame(height: DetailCardLayout.figureLabelHeight)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(String.localized("\(UsageDetailCard.creditAmount(total.used)) credits used, \(UsageDetailCard.creditAmount(total.charged)) charged"))
    }
}

/// The detailed card's last section: the account's recent usage, from this Mac's
/// records at the Token spend pane's prices, or, for Z.ai and Zhipu, the
/// provider's statistics for the whole account, or, for OpenCode Go, its console's
/// log of every request priced as charged.
///
/// **Tokens lead, money follows.** The tokens are counted; the money is those
/// counts at API prices, which a subscription does not pay, so it is the smaller,
/// dimmer line, marked approximate. A provider's own statistics carry no money; its
/// own log carries what it charged, shown as it is.
private struct ActivitySection: View {
    let spend: UsageDetailCard.Spend
    let provider: Provider
    var parts: Set<CardPart> = CardPart.history
    var promptCache: PromptCacheReading?
    var lastStep: AgentActivity.Step?

    /// The provider's figures rather than this Mac's: headed and footed as such. Read
    /// off the ledger once there is one, since OpenCode Go's source depends on whether
    /// a console session is kept.
    private var isAccountWide: Bool {
        if case .ledger(let ledger) = spend {
            return ledger.origin == .providerStatistics || ledger.origin == .providerLogs
        }
        return provider.cardHistory == .accountStatistics || provider.cardHistory == .accountLogs
    }

    private var currency: String? {
        if case .ledger(let ledger) = spend { return ledger.currency }
        return nil
    }

    private var isCharged: Bool {
        if case .ledger(let ledger) = spend { return ledger.origin == .providerLogs }
        return false
    }

    private static let span = 31

    var body: some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.activitySpacing) {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 1)

            Text(isAccountWide ? String.localized("Whole account") : String.localized("On this Mac"))
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.5))
                .frame(height: DetailCardLayout.figureLabelHeight)

            switch spend {
            case .reading:
                message(isAccountWide
                    ? String.localized("Reading the account's records…")
                    : String.localized("Reading local records…"))
            case .empty:
                message(String.localized("No history yet"))
            case .failed:
                message(String.localized("Couldn't read the history."))
            case .signedOut:
                message(String.localized("The console session has expired. Read it again in Settings."))
            case .ledger(let ledger):
                let month = ledger.total(overLast: Self.span)
                if parts.contains(.figures) { figures(ledger, month: month) }
                if parts.contains(.chart) {
                    DaysChart(days: ledger.recent(Self.span), slots: Self.span)
                        .frame(height: DetailCardLayout.chartHeight)
                }
                if parts.contains(.topModel) { topModel(ledger) }
                if parts.contains(.cacheHitRate) { cacheHitRate(ledger) }
                if let promptCache, parts.contains(.promptCache) {
                    PromptCacheRow(reading: promptCache)
                } else if let lastStep, parts.contains(.lastStep) {
                    LastStepRow(step: lastStep)
                }
                // Only where the figures are not this Mac's own: those carry no line saying the
                // money is an estimate (the Token spend pane says so).
                if (isCharged || isAccountWide), !parts.isDisjoint(with: [.figures, .chart, .topModel]) {
                    Text(isCharged
                        ? String.localized("Costs as \(provider.displayName) charged them, for the whole account.")
                        : String.localized("From \(provider.displayName), for the whole account."))
                        .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.4))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(height: DetailCardLayout.footnoteHeight)
                }
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
            .foregroundStyle(.primary.opacity(0.45))
            .frame(height: DetailCardLayout.rowTextLineHeight)
    }

    /// No money line where there is no money anywhere (a provider's own statistics,
    /// or nothing priced), not a blank band; one priced column keeps the line on all
    /// three, level.
    private static func hasMoneyLine(_ month: (tokens: Int, cost: Double, unpriced: Int),
                                     isAccountWide: Bool, isCharged: Bool) -> Bool {
        (isCharged || !isAccountWide) && month.cost > 0
    }

    private func figures(_ ledger: UsageLedger, month: (tokens: Int, cost: Double, unpriced: Int)) -> some View {
        let today = ledger.today
        let week = ledger.total(overLast: 7)
        let priced = Self.hasMoneyLine(month, isAccountWide: isAccountWide, isCharged: isCharged)
        return HStack(alignment: .top, spacing: 8) {
            figure(String.localized("Today"), tokens: today?.tokens ?? 0, cost: today?.cost ?? 0,
                   unpriced: today?.unpricedTokens ?? 0, priced: priced)
            figure(String.localized("7 days"), tokens: week.tokens, cost: week.cost, unpriced: week.unpriced, priced: priced)
            figure(String.localized("31 days"), tokens: month.tokens, cost: month.cost, unpriced: month.unpriced, priced: priced)
        }
        .frame(height: priced ? DetailCardLayout.figuresHeight : DetailCardLayout.unpricedFiguresHeight, alignment: .top)
    }

    /// **No money line for work nobody priced.** A day on a model with no published
    /// price costs something; "$0.00" would say nothing. **A `*` where only part was
    /// priced** (#90), as the Token spend pane marks it: a model with no published
    /// price is left out of the money, and an unmarked "$0.04" under 740M tokens read
    /// as the cost of all of them.
    private func figure(_ label: String, tokens: Int, cost: Double, unpriced: Int, priced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2 * PanelMetrics.scale) {
            Text(verbatim: label)
                .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                .foregroundStyle(.primary.opacity(0.45))
                .frame(height: DetailCardLayout.figureLabelHeight)
            Text(verbatim: TokenCount.short(tokens))
                .font(.system(size: DetailCardLayout.figureFontSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(height: DetailCardLayout.figureValueHeight)
            if priced {
                Text(verbatim: cost > 0
                    ? AccountUsageCard.money(cost, currency: currency, isCharged: isCharged) + (unpriced > 0 ? "*" : "")
                    : " ")
                    .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary.opacity(0.45))
                    .frame(height: DetailCardLayout.figureLabelHeight)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(String.localized("\(TokenCount.short(tokens)) tokens"))
    }

    /// Over the same month as the top model. Absent, not "0%", where the records do
    /// not sort every token into its kind (a provider's own statistics never do).
    @ViewBuilder
    private func cacheHitRate(_ ledger: UsageLedger) -> some View {
        if let rate = ledger.cacheHitRate(overLast: Self.span) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(localized: "Cache hit rate")
                    .foregroundStyle(.primary.opacity(0.45))
                Spacer(minLength: 0)
                Text(verbatim: "\(Int((rate * 100).rounded()))%")
                    .foregroundStyle(.primary.opacity(0.9))
                    .monospacedDigit()
            }
            .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
            .lineLimit(1)
            .frame(height: DetailCardLayout.rowTextLineHeight)
        }
    }

    @ViewBuilder
    private func topModel(_ ledger: UsageLedger) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(localized: "Top model")
                .foregroundStyle(.primary.opacity(0.45))
            Spacer(minLength: 0)
            if let top = ledger.topModel(overLast: Self.span) {
                Text(verbatim: "\(top.name) · \(Int((top.share * 100).rounded()))%")
                    .foregroundStyle(.primary.opacity(0.9))
                    .truncationMode(.middle)
            } else {
                Text(verbatim: "—")
                    .foregroundStyle(.primary.opacity(0.45))
            }
        }
        .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
        .lineLimit(1)
        .frame(height: DetailCardLayout.rowTextLineHeight)
    }
}

/// The prompt cache that lapses soonest: "Prompt cache (1 hr) · 38 min left"
/// for one Claude Code conversation. Codex is not timed: a signed-in Codex
/// keeps its cache, and the log does not state a lifetime. For several, "Prompt cache · 3 chats · Soonest in
/// 10 min" with **the name of that conversation under it** — a countdown
/// without a name is one the reader cannot act on, and the rest are listed in
/// Settings. "Expired" once none is alive: the next message then writes its
/// context to the cache again, at the higher rate.
///
/// **The soonest, not the latest.** The one about to lapse is the one worth
/// a message now; the one just used has an hour either way.
///
/// **The soonest, not the latest**: the one about to lapse is worth a message now.
/// Ticks every half minute so a card left open does not hold a stale countdown;
/// gone once the last session is a day old.
private struct PromptCacheRow: View {
    let reading: PromptCacheReading

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let live = reading.alive(at: now)
            let lapsed = reading.lastLapsed ?? reading.live.map(\.lapse).max { $0.expiresAt < $1.expiresAt }
            if let urgent = live.first {
                let soonest = urgent.lapse
                VStack(alignment: .leading, spacing: 2 * PanelMetrics.scale) {
                    row(
                        live.count == 1
                            ? String.localized("Prompt cache (\(Self.duration(soonest.lifetime)))")
                            : String.localized("Prompt cache · \("\(live.count)") chats"),
                        Self.timeLeft(soonest, now: now, several: live.count > 1),
                        lapsed: false
                    )
                    if live.count > 1 {
                        Text(verbatim: urgent.displayName)
                            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.45))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(height: DetailCardLayout.footnoteHeight, alignment: .leading)
                    }
                }
            } else if let lapsed, now.timeIntervalSince(lapsed.expiresAt) < PromptCacheLapse.staleAfter {
                row(String.localized("Prompt cache (\(Self.duration(lapsed.lifetime)))"),
                    String.localized("Expired"),
                    lapsed: true)
            }
        }
    }

    private func row(_ label: String, _ value: String, lapsed: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: label)
                .foregroundStyle(.primary.opacity(0.45))
            Spacer(minLength: 0)
            Text(verbatim: value)
                .foregroundStyle(.primary.opacity(lapsed ? 0.45 : 0.9))
                .monospacedDigit()
        }
        .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
        .lineLimit(1)
        .frame(height: DetailCardLayout.rowTextLineHeight)
    }

    private static func duration(_ seconds: TimeInterval) -> String { PromptCacheLapse.duration(seconds) }

    private static func timeLeft(_ lapse: PromptCacheLapse, now: Date, several: Bool) -> String {
        let left = duration(lapse.expiresAt.timeIntervalSince(now))
        return several ? .localized("Soonest in \(left)") : .localized("\(left) left")
    }
}

/// "≈ 68 tok/s · 12 sec. ago": Codex's last timed model call (#126). The time is
/// the point: one that stops moving while the ring turns is a Codex that stopped
/// answering, so it ticks on its own and an hour-old step is not drawn.
private struct LastStepRow: View {
    let step: AgentActivity.Step

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let elapsed = context.date.timeIntervalSince(step.finishedAt)
            if elapsed < AgentActivity.Step.staleAfter {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(localized: "Last step's speed")
                        .foregroundStyle(.primary.opacity(0.45))
                    Spacer(minLength: 0)
                    Text(verbatim: Self.value(step, elapsed: elapsed))
                        .foregroundStyle(.primary.opacity(0.9))
                        .monospacedDigit()
                }
                .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
                .lineLimit(1)
                .frame(height: DetailCardLayout.rowTextLineHeight)
            }
        }
    }

    static func value(_ step: AgentActivity.Step, elapsed: TimeInterval) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = LocalizationSource.locale
        formatter.unitsStyle = .short
        let ago = formatter.localizedString(fromTimeInterval: -max(1, elapsed))
        let speed = String(Int(step.tokensPerSecond.rounded()))
        return .localized("≈ \(speed) tok/s · \(ago)")
    }
}

/// A month of days as bars, today's lit. Static: the card is on a panel that never
/// becomes key, where a hover readout would not fire. **Bars are sized for the
/// whole span, not for the days on record**: a ledger starting today has one day,
/// its one bar took the full width, and the stub rule below (never shorter than it
/// is wide) made it a disc as wide as the card over the rows under the chart.
private struct DaysChart: View {
    let days: [LedgerDay]
    let slots: Int
    var label = String.localized("Tokens per day")

    var body: some View {
        GeometryReader { proxy in
            let peak = max(days.map(\.tokens).max() ?? 1, 1)
            let count = max(days.count, slots, 1)
            let spacing = max(proxy.size.width / CGFloat(count) * 0.3, 1.5)
            let width = max((proxy.size.width - spacing * CGFloat(count - 1)) / CGFloat(count), 1)

            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(days) { day in
                    let isToday = Calendar.current.isDateInToday(day.date)
                    Capsule()
                        .fill(Color.primary.opacity(isToday ? 0.9 : (day.tokens > 0 ? 0.32 : 0.12)))
                        // A day with any work keeps a visible stub, so a quiet
                        // day reads as quiet rather than as missing.
                        .frame(
                            width: width,
                            height: day.tokens > 0
                                ? min(max(proxy.size.height * CGFloat(day.tokens) / CGFloat(peak), width), proxy.size.height)
                                : min(width, 2)
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// Each coupon row's rectangle in the card body, so the detail can sit
/// inside that body instead of past its foot.
private struct CouponRowFrameKey: PreferenceKey {
    static let defaultValue: [ResetCouponSlot: CGRect] = [:]

    static func reduce(
        value: inout [ResetCouponSlot: CGRect],
        nextValue: () -> [ResetCouponSlot: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// The mark that opens a coupon's explanation and its use button. Same role
/// as the prediction's question mark. The detail is a panel inside the card,
/// so opening it does not grow the card.
private struct ResetCouponDetailMark: View {
    var open: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let side = DetailCardLayout.rowTextLineHeight
        Image(systemName: open ? "info.circle.fill" : "info.circle")
            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .semibold))
            .foregroundStyle(.primary.opacity(hovering || open ? 1 : 0.75))
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .overlay {
                PointerHand(onHover: { hovering = $0 }, onClick: action)
            }
            .accessibilityElement()
            .accessibilityLabel(String.localized("Reset card details"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(localized: "Reset card details"), action)
    }
}

/// A use or cancel control that reads as a button. The panel never becomes
/// key, so the press is `PointerHand`, the same path as the other card
/// controls. The words are not a line of body copy.
private struct ResetCouponButton: View {
    let title: String
    var prominent: Bool
    var enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Text(verbatim: title)
            .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(prominent ? Color.white.opacity(enabled ? 1 : 0.7) : Color.primary.opacity(enabled ? 1 : 0.4))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                prominent
                    ? AnyShapeStyle(Color.accentColor.opacity(enabled ? (hovering ? 1 : 0.92) : 0.35))
                    : AnyShapeStyle(Color.primary.opacity(enabled ? (hovering ? 0.16 : 0.1) : 0.06)),
                in: Capsule()
            )
            .overlay {
                PointerHand(onHover: { hovering = $0 }) {
                    guard enabled else { return }
                    action()
                }
            }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(verbatim: title)) {
                guard enabled else { return }
                action()
            }
    }
}

/// A figure with no percentage behind it, for a provider that reports one.
///
/// No bar: there is nothing to fill it with. A bar drawn at zero beside a real
/// balance would read as an empty account, which is the opposite of what a
/// healthy balance means.
///
/// No explanatory line under it either. It said that the provider reports no
/// limit to measure the figure against, which is true and is also the one
/// thing the card has already made obvious by having nothing else on it.
private struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .foregroundStyle(.primary)
                .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))

            Spacer(minLength: 0)

            Text(value)
                .font(.system(size: DetailCardLayout.rowFontSize, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.9))
                .lineLimit(1)
                .layoutPriority(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

private struct MetricRow: View {
    let metric: UsageMetric
    let showsTrend: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.rowInternalSpacing) {
            ValueRow(title: metric.label, value: metric.valueText)
            if showsTrend {
                MetricTrendLine(points: metric.history)
                    .frame(height: DetailCardLayout.chartHeight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(metric.label)
                    .accessibilityValue(MetricTrendLine.summary(of: metric))
            }
        }
    }
}

/// A metric's series as a line, placed by time and scaled between its own
/// lowest and highest point, with the newest point marked.
///
/// **Static, like the days chart above it** — the panel never becomes key, so
/// a hover readout would not fire. Settings draws the same series with one.
/// **Placed by time, not by index**, so a gap in the program's points reads as
/// a gap rather than being closed up into an even line it never reported.
/// **One colour whichever way it moves**: lower is better for a first token's
/// time and worse for an output rate, and only the program knows which this is.
struct MetricTrendLine: View {
    let points: [UsageMetric.Point]
    var lineWidth: CGFloat = 1.5 * PanelMetrics.scale
    var colour: Color = .primary.opacity(0.75)

    /// Room round the plot so the line's ends and the newest point's mark are not cut.
    var inset: CGFloat { lineWidth * 2 }

    var body: some View {
        Canvas { context, size in
            guard let path = Self.path(points, in: size, inset: inset) else { return }
            context.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            if let last = Self.location(of: points.count - 1, in: points, size: size, inset: inset) {
                let dot = lineWidth * 2.4
                context.fill(Path(ellipseIn: CGRect(x: last.x - dot / 2, y: last.y - dot / 2, width: dot, height: dot)),
                             with: .color(colour))
            }
        }
    }

    static func location(of index: Int, in points: [UsageMetric.Point], size: CGSize, inset: CGFloat) -> CGPoint? {
        guard points.indices.contains(index), let first = points.first, let last = points.last else { return nil }
        let span = last.at.timeIntervalSince(first.at)
        guard span > 0 else { return nil }
        let values = points.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let width = max(size.width - inset * 2, 1)
        let height = max(size.height - inset * 2, 1)
        let point = points[index]
        let x = inset + width * CGFloat(point.at.timeIntervalSince(first.at) / span)
        let y = high > low
            ? inset + height * CGFloat(1 - (point.value - low) / (high - low))
            : size.height / 2
        return CGPoint(x: x, y: y)
    }

    private static func path(_ points: [UsageMetric.Point], in size: CGSize, inset: CGFloat) -> Path? {
        let locations = points.indices.compactMap { location(of: $0, in: points, size: size, inset: inset) }
        guard locations.count >= 2 else { return nil }
        var path = Path()
        path.addLines(locations)
        return path
    }

    static func summary(of metric: UsageMetric) -> String {
        let values = metric.history.map(\.value)
        guard let low = values.min(), let high = values.max() else { return metric.valueText }
        return .localized("\(metric.valueText). Lowest \(metric.text(for: low)), highest \(metric.text(for: high)).")
    }
}

private struct ProgressMetricRow: View {
    let title: String
    let resetDescription: String
    let progress: Double
    let accent: Color
    let percentageText: String
    let isSpent: Bool
    let showsRemaining: Bool
    /// The exhaustion line, already worded, or nil when this row stays quiet.
    var forecast: BurnRate.CardLine?
    /// The detailed card's estimate of what the window is worth. Nil draws no line.
    var value: String?
    /// The allowance in its own unit, "5,843 / 6,000", beside the name. The line is
    /// the name's either way, so the row's height does not change.
    var amount: String?

    private var figureLabel: String {
        showsRemaining
            ? .localized("\(percentageText) Left")
            : .localized("\(percentageText) Used")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DetailCardLayout.rowInternalSpacing) {
            // The name gets the row to itself. Sharing the line with the reset time falls
            // apart once a limit is scoped ("5-hour limit · Claude and GPT" next to "Resets
            // 9月6日 18:14" does not fit 250pt) and it was the *name* that got cut.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)

                if let amount {
                    Spacer(minLength: 0)
                    // Dim, like the reset line. **The figure outranks the name** (#123): a cut name
                    // still says which limit this is, a cut "5,843 / 6,…" says a wrong number. Above
                    // a million it is abbreviated (`creditAmount`) to leave the name its room.
                    Text(verbatim: amount)
                        .foregroundStyle(.primary.opacity(0.45))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .layoutPriority(2)
                }
            }
            .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))

            ProgressView(value: progress)
                .progressViewStyle(PulseProgressStyle(accent: accent))

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // **The word has to follow the figure.** `percentageText` is what is *left* when
                // the setting is on, and this said "Used" regardless ("12% Used" on the card
                // while the rail said "12% left"). Built outside the call, not as a ternary:
                // `Scripts/localization-keys.py` reads a conditional there as the bare tail,
                // "Left", which matched an unrelated key and let a missing one through.
                Text(figureLabel)
                    .font(.system(size: DetailCardLayout.rowFontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(accent)
                    // **The figure keeps its line.** The reset line beside it
                    // took the room first, and a long one — Russian's
                    // "Сброс 9 нояб., 00:00", an expiry in lots — folded
                    // "Осталось 58%" onto two lines, a row taller than the card
                    // is budgeted for. The reset line gives way instead.
                    // The colour stays the ring's: the scheme, including Quiet,
                    // is what `accent` already decided.
                    .fixedSize()
                    // Swapped outright: a cross-fade drew two figures over each other, and a numeric
                    // roll left the digits blank mid-turn for most of a sweep, since every switch
                    // restarts it.
                    .contentTransition(.identity)

                Spacer(minLength: 0)

                Text(resetDescription)
                    .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.45))
                    .lineLimit(1)
                    // Smaller before it is cut short.
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
            }

            if let value {
                Text(verbatim: value)
                    .font(.system(size: DetailCardLayout.rowFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.45))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            burnLine
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(
            (showsRemaining
                ? String.localized("\(percentageText) left. \(resetDescription)")
                : String.localized("\(percentageText) used. \(resetDescription)"))
                + (amount.map { " \($0)" } ?? "")
                + (forecast.map { " \($0.spoken)" } ?? "")
        )
    }
}

extension ProgressMetricRow {
    /// The projection under the limit. Quieter than the percentage beside it:
    /// lasting is a restrained green, and a pace that may not last is a
    /// restrained amber. Drawn whenever the estimate is on and this window is
    /// the one it speaks for, including when nothing has been spent.
    @ViewBuilder
    var burnLine: some View {
        if let forecast, !isSpent {
            let ink = ForecastLineInk.style(for: forecast.tone)
            if let note = forecast.note {
                // One extra line, only while the window is barely open and
                // already well used. The frame reserves a forecast line on
                // every limit. The weekly row draws the lasting sentence or
                // its pace; a shorter stated window uses its own reserved
                // line only when it runs out before its reset. The note
                // stays inside that budget.
                VStack(alignment: .leading, spacing: DetailCardLayout.headerLineSpacing) {
                    forecastSentence(forecast.text, ink: ink)
                    Text(verbatim: note)
                        .font(.system(size: DetailCardLayout.footnoteFontSize, weight: .regular, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.4))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            } else {
                forecastSentence(forecast.text, ink: ink)
            }
        }
    }

    private func forecastSentence(_ text: String, ink: ForecastLineInk) -> some View {
        Text(verbatim: text)
            .foregroundStyle(ink.lineColor)
            .font(.system(size: DetailCardLayout.rowFontSize, weight: ink.fontWeight, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

private struct PulseProgressStyle: ProgressViewStyle {
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        UsageBar(
            fraction: configuration.fractionCompleted ?? 0,
            accent: accent,
            track: Color.primary.opacity(0.17),
            style: PanelMetrics.usageBarStyle,
            scale: PanelMetrics.scale
        )
        .frame(height: DetailCardLayout.progressBarHeight)
    }
}


/// The card's surface. Solid, the outline filled in one go. Glass, the body and
/// tail as **two pieces of glass the system fuses**: drawn as one outline, the
/// tail was thin enough to be all rim and refracted sharply and lighter than the
/// blurred body, like a crystal stuck onto the card. In a `GlassEffectContainer`
/// they join with one continuous surface and a smooth neck. Only the surface: the
/// content is masked to the whole outline. The spacing is what the pieces fuse
/// across; the tail already overlaps, so it only has to be small (40 rippled the
/// body's edge beside the tail).
private struct LiquidBubbleSurface: View {
    let bubble: UsageBubbleShape
    let usesGlass: Bool

    var body: some View {
        if #available(macOS 26, *), usesGlass {
            GlassEffectContainer(spacing: 12 * PanelMetrics.scale) {
                ZStack {
                    PanelSurface(shape: bubble.only(.body), usesGlass: true)
                    PanelSurface(shape: bubble.only(.tail), usesGlass: true)
                }
            }
        } else {
            PanelSurface(shape: bubble, usesGlass: usesGlass)
        }
    }
}
#Preview("Detail card") {
    UsageDetailCard(
        usage: .unavailable(.claudeCode, reason: .loading),
        edge: .right,
        pointerCenter: DetailCardLayout.estimatedHeight / 2,
        openSettings: {}
    )
    .padding(40)
    .background(.gray)
}
