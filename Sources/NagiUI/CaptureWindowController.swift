import AppKit
import NagiCore
import SwiftUI

/// A panel that can take keyboard focus while the app is a menu-bar accessory.
/// `NSPanel` refuses key status by default, which would make the editor unusable.
final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// No title bar: it would put an empty strip above the filename row, and
    /// would impose the system's corner radius. `CaptureView` draws the rounded
    /// background, the border and the close button instead.
    static let captureStyle: NSWindow.StyleMask = [.borderless, .resizable]

    /// Invoked before the key equivalent reaches the view hierarchy. Returning
    /// true consumes the event.
    var onCommand: ((CaptureCommand) -> Void)?

    /// Whether the stash list is open, and so entitled to the keyboard.
    var isStashListOpen: (() -> Bool)?
    var onStashListCommand: ((StashListCommand) -> Void)?

    /// Reports the filename field's text while it holds an uncommitted reading,
    /// `nil` otherwise.
    var onFilenameCompositionChange: ((String?) -> Void)?

    /// Claims ⌘Return / ⌘⇧S / ⌘, before the focused `NSTextView` sees them, and
    /// steps out of Escape's way while an IME conversion is in flight.
    ///
    /// Escape is deliberately not matched as a command, but it does pass through
    /// here: a bare Escape *is* a key equivalent, so `super` walks the view tree
    /// and `CaptureView`'s hidden `.cancelAction` button consumes it — which is how
    /// Escape hides the window from anywhere, the body included.
    ///
    /// The button does not look at marked text, so mid-conversion that same walk
    /// would take a keystroke the user meant for the input method and close the
    /// window with it — and the half-typed reading would be **thrown away**, not
    /// kept: `setMarkedText` posts no `textDidChange` (measured, on a detached
    /// view and on a hosted first-responder one, against a delegate that
    /// demonstrably sees `insertText`), so an uncommitted `かんじ` never reaches
    /// `session.body` and `suspend()` has nothing to persist. Hence the guard:
    /// while the first responder is composing, do **not** call `super` — that is
    /// what keeps the button from seeing the event — and return `false` so AppKit
    /// carries on to ordinary `keyDown` dispatch, where `interpretKeyEvents` hands
    /// Escape to the input method and only the conversion is cancelled. See the
    /// Escape rule in `CLAUDE.md`.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if CaptureKeyBinding.isBareEscape(event), isComposing { return false }
        if handleForStashList(event) { return true }

        if let command = CaptureKeyBinding.command(for: event) {
            onCommand?(command)
            reportFilenameComposition()
            return true
        }
        let consumed = super.performKeyEquivalent(with: event)
        if consumed { reportFilenameComposition() }
        return consumed
    }

    /// Every key event passes through here unless the key equivalent stage
    /// consumed it first — `performKeyEquivalent` reports on those paths.
    override func sendEvent(_ event: NSEvent) {
        if handleForStashList(event) { return }
        super.sendEvent(event)
        switch event.type {
        case .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown:
            reportFilenameComposition()
        default:
            break
        }
    }

    /// Gives the open stash list the keyboard, whichever view has focus.
    ///
    /// Focus stays in the editor while the list is open, so the panel has to take
    /// the keys before the responder chain does. Called from both stages of
    /// dispatch — Escape has to be claimed at the key-equivalent stage, ahead of
    /// the `.cancelAction` button, and not every bare key is sure to visit that
    /// stage. An event consumed at the first never reaches the second, so nothing
    /// fires twice.
    ///
    /// Ordinary typing is swallowed rather than let through to the body behind
    /// the list: the ⌫ meant to correct a typo there would delete a stash.
    /// Auto-repeat only moves the selection, for the same reason — a held ⌫ would
    /// empty the list, and only the last deletion can be undone.
    ///
    /// During a conversion every key belongs to the input method.
    private func handleForStashList(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, isStashListOpen?() == true, !isComposing else { return false }

        guard let command = CaptureKeyBinding.stashListCommand(
            keyCode: event.keyCode, modifiers: event.modifierFlags
        ) else {
            return CaptureKeyBinding.isPlainTyping(event.modifierFlags)
        }
        let isMovement = command == .selectPrevious || command == .selectNext
        if isMovement || !event.isARepeat { onStashListCommand?(command) }
        return true
    }

    /// Gives the filename field's editor the app's caret and selection colours.
    /// It is SwiftUI's own view, reachable only once it takes focus.
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        (firstResponder as? NSTextView)?.applyNagiColors()
        return accepted
    }

    /// Publishes what the filename field shows while it holds an uncommitted
    /// reading.
    ///
    /// This exists because the field's width is computed from the filename
    /// *binding*, which a conversion never updates — `setMarkedText` posts no
    /// change (measured for the body; the field editor behaves the same), so the
    /// reading would be cut off at the width of the pre-conversion text, and the
    /// preview of the automatic name drawn on top of it. The body's
    /// `NagiTextView` reports its own conversions by overriding `setMarkedText`;
    /// the filename field cannot — its field editor is SwiftUI's — so the panel
    /// reads the state at the only observation points it has: events passing
    /// through, and `show()`. That is enough because `NSTextInputContext`
    /// handles events synchronously (it answers "consumed?" with a Bool), so by
    /// the time `sendEvent` returns, the marked text is settled.
    ///
    /// The body is excluded by type, not by claiming the first responder must be
    /// a field editor: a conversion in the body leaves the filename as it was.
    func reportFilenameComposition() {
        let composing = isComposing && !(firstResponder is NagiTextView)
        onFilenameCompositionChange?(composing ? (firstResponder as? NSText)?.string ?? "" : nil)
    }

    /// Whether the focused view is holding text an input method has not committed
    /// yet.
    ///
    /// Both editors qualify: the body's `NagiTextView`, and the field editor behind
    /// the filename `TextField` (currently an `NSTextView` of SwiftUI's own, though
    /// that's an implementation detail). `NSTextInputClient` is the protocol that
    /// declares `hasMarkedText()`, so checking it stays correct even if SwiftUI's
    /// field editor changes underneath.
    private var isComposing: Bool {
        (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
    }
}

extension CapturePanel {
    /// Wires the panel's key handling to the app.
    func connect(to env: AppEnvironment) {
        onCommand = { [weak env] command in
            switch command {
            case .save: env?.save()
            case .stash: env?.stash()
            case .settings: env?.showSettings()
            }
        }
        isStashListOpen = { [weak env] in env?.ui.isStashListVisible ?? false }
        onStashListCommand = { [weak env] in env?.perform($0) }

        // The guard is not an optimisation: the panel reports after every key
        // and mouse-down, and an unguarded `@Observable` write would re-render
        // `CaptureView` on each of them.
        onFilenameCompositionChange = { [weak env] text in
            guard let env, env.ui.filenameComposition != text else { return }
            env.ui.filenameComposition = text
        }
    }
}

/// Owns the capture window: creates it lazily, shows it centred and focused,
/// and hides it without destroying the text.
@MainActor
public final class CaptureWindowController {
    private(set) var panel: CapturePanel?
    private let env: AppEnvironment

    /// Remembers size and position between launches. Without it the panel
    /// invites dragging and resizing (it is movable by its background) and then
    /// throws the result away.
    private static let frameAutosaveName = "NagiCaptureWindow"

    public init(env: AppEnvironment) {
        self.env = env
    }

    public var isVisible: Bool { panel?.isVisible ?? false }

    public func show() {
        let isFirstUse = panel == nil
        let panel = panel ?? makePanel()
        self.panel = panel

        // Only place it ourselves when there is nothing worth restoring, or when
        // the remembered frame is off-screen (an external display went away).
        if isFirstUse, !panel.setFrameUsingName(Self.frameAutosaveName) {
            centerOnActiveScreen(panel)
        } else if !isOnAnyScreen(panel) {
            centerOnActiveScreen(panel)
        }

        // An accessory app must activate itself or the panel gets no key events.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        // The composition flag can be stale here: the panel only reports when an
        // event passes through it, and a conversion that ended while the window
        // was hidden produced no event this panel saw. Re-read reality now, or
        // the filename field stays sized for the old reading until the first keystroke.
        panel.reportFilenameComposition()

        // Land the caret in the body so the user can type immediately; the
        // request carries a fresh token so it re-fires even though the view was
        // never torn down.
        env.ui.focusRequest = .body
    }

    /// Orders the panel out. Persisting the draft is `AppEnvironment`'s job —
    /// this stays a pure window operation.
    public func hide() {
        panel?.saveFrame(usingName: Self.frameAutosaveName)
        panel?.orderOut(nil)
    }

    private func makePanel() -> CapturePanel {
        let panel = CapturePanel(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 440),
            styleMask: CapturePanel.captureStyle,
            backing: .buffered,
            defer: false
        )

        // The window itself is clear; the shadow follows what `CaptureView` draws.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.minSize = NSSize(width: 420, height: 260)

        panel.connect(to: env)

        let root = CaptureView(
            session: env.session,
            ui: env.ui,
            onRequestHide: { [weak env] in env?.hideCaptureWindow() }
        )
        .environment(env)

        panel.contentView = NSHostingView(rootView: root)

        return panel
    }

    /// True when the panel's remembered frame still intersects a live screen.
    private func isOnAnyScreen(_ panel: NSWindow) -> Bool {
        NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
    }

    /// Centres on whichever screen the pointer is on, so the window appears
    /// where the user is looking in a multi-display setup.
    private func centerOnActiveScreen(_ panel: NSWindow) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
        guard let visible = screen?.visibleFrame else {
            panel.center()
            return
        }

        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: visible.midX - size.width / 2,
            // Slightly above centre reads better than dead centre.
            y: visible.midY - size.height / 2 + visible.height * 0.06
        ))
    }
}
