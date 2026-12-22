import AppKit
import NagiCore
import SwiftUI

/// The capture window's contents: a header row with the filename and the
/// destination folder, the body, a footer, and the stash list floating above the
/// footer.
///
/// It also draws the window itself — background, corners, border, close button —
/// because `CapturePanel` is borderless.
public struct CaptureView: View {
    @Bindable var session: DraftSession
    @Bindable var ui: CaptureUIState
    let onRequestHide: () -> Void

    /// Supplied by the window controller so this view can stay unaware of AppKit.
    @Environment(AppEnvironment.self) private var env

    @FocusState private var focusedField: CaptureUIState.Field?

    /// The body is an `NSViewRepresentable`, which `@FocusState` does not reach.
    /// It gets the request's token instead and makes itself first responder.
    @State private var bodyFocusToken: UUID?

    @State private var isFilenameHovered = false

    private var strings: Strings { env.strings }

    private static let cornerRadius: CGFloat = 14
    private static let headerHeight: CGFloat = 52
    private static let footerHeight: CGFloat = 50
    private static let footerPadding: CGFloat = 12
    private static let settingsButtonSize: CGFloat = 30
    private static let footerSpacing: CGFloat = 4

    private static let nameFont = Font.system(size: 15, weight: .semibold)
    private static let nameNSFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private static let automaticNameNSFont = NSFont.systemFont(ofSize: 15)
    private static let filenamePadding: CGFloat = 8
    private static let pathNSFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)

    /// Advance width of `text`.
    private static func width(of text: String, in font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    init(session: DraftSession, ui: CaptureUIState, onRequestHide: @escaping () -> Void) {
        self.session = session
        self.ui = ui
        self.onRequestHide = onRequestHide
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                Hairline()
                bodyEditor
            }
            .overlay(alignment: .bottomLeading) { stashList }
            Hairline()
            footer
        }
        .background(Palette.windowBackground.ui)
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .strokeBorder(Palette.windowBorder.ui)
                .allowsHitTesting(false)
        }
        .onChange(of: ui.focusRequest) { _, request in
            guard let request else { return }
            switch request.field {
            case .filename:
                focusedField = .filename
            case .body:
                focusedField = nil
                bodyFocusToken = request.token
            }
            ui.focusRequest = nil
        }
        .background(keyboardShortcuts)
    }

    // MARK: - header

    private var header: some View {
        HStack(spacing: 0) {
            closeButton
                .padding(.trailing, 14 - Self.filenamePadding)
            HStack(spacing: 6) {
                filenameField
                if isShowingAutomaticName { automaticNameTag }
            }
            // The name is what matters here; in a narrow window the path gives way.
            .layoutPriority(1)
            Spacer(minLength: 14)
            destinationChip
        }
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .frame(height: Self.headerHeight)
    }

    private var closeButton: some View {
        Button(action: onRequestHide) {
            Circle()
                .fill(Palette.closeButton.ui)
                .frame(width: 12, height: 12)
                // A 12pt target is hard to hit; widen it without moving anything.
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-6)
        .help(strings.close + " esc")
        .accessibilityLabel(strings.close)
    }

    /// As wide as its text. Bare until the pointer or the caret is in it, so that
    /// it reads as a heading but shows itself to be a field when approached.
    private var filenameField: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            filenameTextField
            if let suffix = NoteWriter.markdownSuffix(for: shownFilename) {
                Text(suffix)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Palette.textFaint.ui)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Self.filenamePadding)
        .frame(height: 30)
        .background(
            focusedField == .filename || isFilenameHovered ? Palette.field.ui : .clear,
            in: RoundedRectangle(cornerRadius: 7)
        )
        .contentShape(Rectangle())
        // The text field covers only the text; the rest of the box is the field too.
        .onTapGesture { focusedField = .filename }
        .onContinuousHover { phase in
            switch phase {
            case .active:
                isFilenameHovered = true
                NSCursor.iBeam.set()
            case .ended:
                isFilenameHovered = false
                NSCursor.arrow.set()
            }
        }
    }

    /// The name as it stands on screen: the reading being converted, the typed
    /// name, or the automatic one.
    private var shownFilename: String {
        if let composition = ui.filenameComposition { return composition }
        return isShowingAutomaticName ? session.automaticFilename : session.filename
    }

    private var isShowingAutomaticName: Bool {
        session.isFilenameBlank && !ui.isFilenameComposing
    }

    private var filenameTextField: some View {
        let isAutomatic = isShowingAutomaticName
        let width = Self.width(of: shownFilename, in: isAutomatic ? Self.automaticNameNSFont : Self.nameNSFont)
        return TextField("", text: $session.filename)
            .textFieldStyle(.plain)
            .font(Self.nameFont)
            .foregroundStyle(Palette.textPrimary.ui)
            .focused($focusedField, equals: .filename)
            .accessibilityLabel(strings.filename)
            // Enter in the name field jumps to the body rather than saving, so a
            // stray Return never writes a half-written note.
            //
            // It has to go through `ui.focusRequest`, not `focusedField`: nothing
            // in the tree claims `.body` for `@FocusState` any more — the body is
            // an `NSViewRepresentable`, which `@FocusState` does not reach — so
            // writing `.body` there matches no view and focus simply stays put.
            // Measured.
            .onSubmit { ui.focusRequest = .body }
            // Room for the caret after the last character.
            .frame(maxWidth: width.rounded(.up) + 2)
            // Not while a conversion is in flight: the reading on screen never
            // reaches the binding, so the preview would be drawn under it.
            // `CapturePanel.reportFilenameComposition()` supplies the reading.
            .overlay(alignment: .leading) {
                if isAutomatic {
                    Text(session.automaticFilename)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.textFaint.ui)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                }
            }
    }

    private var automaticNameTag: some View {
        Text(strings.automaticName)
            .font(.system(size: 11))
            .foregroundStyle(Palette.textSecondary.ui)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 20)
            .overlay {
                // Just short of a full pill: at exactly half the height the
                // stroke leaves specks where the arcs meet.
                RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.tagBorder.ui)
            }
    }

    private var destinationChip: some View {
        let path = env.notesDirectoryDisplay
        return Button { env.chooseNotesDirectory() } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder").font(.system(size: 12))
                Text(path)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    // As wide as the path, up to a limit that leaves the filename
                    // room in the narrowest window.
                    .frame(minWidth: 40, maxWidth: min(Self.width(of: path, in: Self.pathNSFont).rounded(.up) + 1, 170))
            }
            .foregroundStyle(Palette.textSecondary.ui)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Palette.chip.ui, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(QuietButtonStyle())
        .help(strings.changeDestination(path))
        .accessibilityLabel(strings.destinationLabel(path))
        .accessibilityHint(strings.changeFolderHint)
    }

    // MARK: - body

    private var bodyEditor: some View {
        ZStack(alignment: .topLeading) {
            MarkdownTextView(
                text: $session.body,
                isComposing: $ui.isBodyComposing,
                focusToken: bodyFocusToken
            )

            // Not just `session.body.isEmpty`. A Japanese conversion posts no
            // `textDidChange`, so `body` is still "" while the reading is on
            // screen — and the placeholder would sit directly on top of the first
            // word the user types, same inset, same font. For a window whose
            // primary use is "type the first word into an empty editor", that is
            // the common case, not an edge case.
            if session.body.isEmpty && !ui.isBodyComposing {
                Text(strings.bodyPlaceholder)
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.textFaint.ui)
                    .lineLimit(1)
                    .frame(height: MarkdownTheme.lineHeight)
                    .padding(.horizontal, MarkdownTextView.inset.width)
                    .padding(.vertical, MarkdownTextView.inset.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 120)
    }

    // MARK: - stash list

    /// Drawn inside the window rather than as an `NSPopover`: it may not leave the
    /// window, and a popover is a window of its own, which would take the key
    /// presses `CapturePanel` routes to the list.
    @ViewBuilder
    private var stashList: some View {
        if ui.isStashListVisible {
            ZStack(alignment: .bottomLeading) {
                // A click anywhere else in the note closes the list.
                // A button, not a tap gesture: measured, the gesture ignores the
                // click when the window is not key.
                Button { env.perform(.close) } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityHidden(true)

                StashListView(session: session)
                    .frame(width: 348)
                    // Aligned with the button that opened it.
                    .padding(.leading, Self.footerPadding + Self.settingsButtonSize + Self.footerSpacing)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
            }
        }
    }

    // MARK: - footer

    /// The commands act on the note, so with no body there is nothing to offer.
    /// Only the buttons: ⌘⇧S on a note with just a filename still parks it, as it
    /// always has.
    private var hasBody: Bool { !session.isBodyBlank }

    private var footer: some View {
        HStack(spacing: Self.footerSpacing) {
            Button { env.showSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.textSecondary.ui)
                    .frame(width: Self.settingsButtonSize, height: Self.settingsButtonSize)
            }
            .buttonStyle(QuietButtonStyle())
            .help(strings.settings + " ⌘,")
            // .help() is a tooltip, not a label — VoiceOver needs this.
            .accessibilityLabel(strings.settings)

            stashListButton

            if let message = ui.message {
                messageView(message).padding(.leading, 6)
            }

            Spacer(minLength: 8)

            Button { env.stash() } label: {
                shortcutLabel(strings.stash, "⌘⇧S")
                    .foregroundStyle(hasBody ? Palette.textBody.ui : Palette.textFaint.ui)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!hasBody)
            .help(strings.stashHelp)

            Button { env.save() } label: {
                shortcutLabel(strings.save, "⌘↩", weight: .semibold, onAccent: true)
            }
            .buttonStyle(AccentButtonStyle(height: 30, horizontalPadding: 12))
            .disabled(!hasBody)
            .help(strings.saveHelp)
        }
        .font(.system(size: 13))
        .padding(.horizontal, Self.footerPadding)
        .frame(height: Self.footerHeight)
    }

    private var stashListButton: some View {
        let isOpen = ui.isStashListVisible
        return Button { env.toggleStashList() } label: {
            HStack(spacing: 8) {
                Image(systemName: "tray").font(.system(size: 14))
                Text(strings.stashed)
                if !session.stashes.isEmpty {
                    Text("\(session.stashes.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary.ui)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18, maxHeight: 18)
                        .background(Palette.badge.ui, in: Capsule())
                }
            }
            .foregroundStyle(isOpen ? Palette.textPrimary.ui : Palette.textSecondary.ui)
            .padding(.horizontal, 9)
            .frame(height: 30)
            .fixedSize()
        }
        .buttonStyle(QuietButtonStyle(isActive: isOpen))
        .help(strings.openStashedHelp)
        .accessibilityLabel(strings.stashedCount(session.stashes.count))
    }

    private func shortcutLabel(
        _ title: String,
        _ shortcut: String,
        weight: Font.Weight = .regular,
        onAccent: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Text(title).fontWeight(weight)
            Text(shortcut)
                .font(.system(size: 11))
                // On the accent fill the label's own colour, softened: the
                // secondary text colour is made for the window background.
                .foregroundStyle(onAccent ? AnyShapeStyle(.foreground.opacity(0.75))
                                 : AnyShapeStyle(hasBody ? Palette.textSecondary.ui : Palette.textFaint.ui))
        }
        .fixedSize()
    }

    /// Inline feedback.
    ///
    /// The kind is carried by an icon as well as a colour: orange text measures
    /// ~2.3:1 against a light background, and colour alone is invisible to some
    /// readers. The text itself keeps a text colour so it is always legible, and a
    /// tooltip carries the full string when the toolbar truncates it.
    private func messageView(_ message: CaptureUIState.Message) -> some View {
        HStack(spacing: 4) {
            Image(
                systemName: message.kind == .warning
                    ? "exclamationmark.triangle.fill"
                    : "checkmark.circle.fill"
            )
            .foregroundStyle(message.kind == .warning ? Palette.warning.ui : Palette.textSecondary.ui)
            .accessibilityHidden(true)

            Text(message.text)
                .foregroundStyle(Palette.textBody.ui)
                .lineLimit(1)
                .truncationMode(.middle)

            // A discarded draft exists nowhere else, so offer the way back.
            if env.canUndoDiscard {
                Button(strings.undo) { env.undoDiscardStash() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent.ui)
                    .fixedSize()
            }
        }
        .font(.system(size: 11))
        .help(message.text)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(message.kind == .warning ? strings.warning : strings.notice): \(message.text)")
    }

    /// Escape — and it wins wherever focus is, the body included.
    ///
    /// ⌘Return / ⌘⇧S / ⌘, are handled by `CapturePanel.performKeyEquivalent`,
    /// because a hidden zero-sized button does not reliably win the shortcut
    /// against the focused text view. They must NOT also be bound here, or each
    /// press would fire twice — ⌘Return would write two files.
    ///
    /// Escape is different: AppKit accepts an unmodified Escape at the
    /// key-equivalent stage, which runs before the responder chain, so this button
    /// takes it even while the body has focus. Measured. The one exception is an
    /// IME conversion in flight: this button cannot see marked text, so
    /// `CapturePanel.performKeyEquivalent` declines the event before `super` can
    /// walk down here. See the Escape rule in `CLAUDE.md`.
    private var keyboardShortcuts: some View {
        Button("") { onRequestHide() }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}
