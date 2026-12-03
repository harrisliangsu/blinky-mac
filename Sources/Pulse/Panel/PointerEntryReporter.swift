// Copyright (c) 2026 qunqin24. Licensed under the Apache License, Version 2.0.
import AppKit
import SwiftUI

/// Reports when the pointer enters the view it is attached to (as a background).
///
/// SwiftUI's `.onHover` tracks only while the app is active, and Pulse is an
/// `.accessory` app behind a panel that never becomes key, so it stays silent.
/// An `.activeAlways` tracking area reports regardless of the frontmost app.
///
/// Only entering is reported, deliberately. Views appearing or animating under
/// a stationary pointer fire spurious exits; closing the card on one puts the
/// pointer back on a ring, which reopens it, in a loop. Leaving is decided by
/// `PanelPointerWatcher` sampling the real pointer. See Docs/ui/input.md.
struct PointerEntryReporter: NSViewRepresentable {
    let onEnter: () -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onEnter = onEnter
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onEnter = onEnter
    }

    final class TrackingView: NSView {
        var onEnter: (() -> Void)?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()

            // `.inVisibleRect` keeps the area sized to the view, so install it
            // once: re-adding it on every layout pass causes phantom events.
            guard trackingAreas.isEmpty else { return }

            addTrackingArea(
                NSTrackingArea(
                    rect: .zero,
                    options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                    owner: self
                )
            )
        }

        override func mouseEntered(with event: NSEvent) {
            onEnter?()
        }
    }
}

/// Pointing-hand cursor, hover, and the click for a control on the floating
/// panel.
///
/// `.onHover` is silent here (the panel never becomes key). A SwiftUI
/// `Button` is the wrong tool: this window is transparent, so a tracking
/// overlay that returns nil from `hitTest` is a hole — the press lands on
/// whatever is behind Pulse. This view **claims** the point, takes the first
/// click while another app is frontmost (`acceptsFirstMouse`), and fires
/// `onClick` itself.
struct PointerHand: NSViewRepresentable {
    var headerControl: CardHeaderControl? = nil
    var onHover: (Bool) -> Void = { _ in }
    var onClick: () -> Void

    func makeNSView(context: Context) -> HandView {
        let view = HandView()
        view.headerControl = headerControl
        view.onHover = onHover
        view.onClick = onClick
        return view
    }

    func updateNSView(_ view: HandView, context: Context) {
        view.headerControl = headerControl
        view.onHover = onHover
        view.onClick = onClick
    }

    final class HandView: NSView {
        var headerControl: CardHeaderControl?
        var onHover: (Bool) -> Void = { _ in }
        var onClick: () -> Void = {}
        private var pressedInside = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override var mouseDownCanMoveWindow: Bool { false }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            guard trackingAreas.isEmpty else { return }
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero,
                    options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect],
                    owner: self
                )
            )
        }

        override func mouseEntered(with event: NSEvent) {
            NSCursor.pointingHand.set()
            onHover(true)
        }

        override func mouseExited(with event: NSEvent) {
            NSCursor.arrow.set()
            onHover(false)
        }

        override func cursorUpdate(with event: NSEvent) {
            NSCursor.pointingHand.set()
        }

        override func mouseDown(with event: NSEvent) {
            pressedInside = true
        }

        override func mouseUp(with event: NSEvent) {
            defer { pressedInside = false }
            guard pressedInside else { return }
            let local = convert(event.locationInWindow, from: nil)
            guard bounds.contains(local) else { return }
            onClick()
        }
    }
}
