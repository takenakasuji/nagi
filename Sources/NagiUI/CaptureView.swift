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

    private static let cornerRadius: CGFloat = 14
    private static let headerHeight: CGFloat = 52
    private static let footerHeight: CGFloat = 50
    private static let footerPadding: CGFloat = 12
    private static let settingsButtonSize: CGFloat = 30
    private static let footerSpacing: CGFloat = 4

    private static let nameFont = Font.system(size: 15, weight: .semibold)
    private static let nameNSFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private static let pathNSFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    /// Room the hint needs before it is worth drawing at all, rather than
    /// letting it slide under the edge of the field.
    private static let suffixWidth: CGFloat = 28

    /// Advance width of `text`.
    ///
    /// Measured directly with AppKit rather than through a `GeometryReader` and
    /// a preference: preferences set inside a `background` do not reliably reach
    /// the parent, which left the hint permanently invisible.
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
        HStack(spacing: 14) {
            closeButton
            filenameField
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
        .help("閉じる esc")
        .accessibilityLabel("閉じる")
    }

    private var filenameField: some View {
        // The placeholder is drawn by `filenameHint`, which also has to show a
        // name that changes every second.
        TextField("", text: $session.filename)
            .textFieldStyle(.plain)
            .font(Self.nameFont)
            .foregroundStyle(Palette.textPrimary.ui)
            .focused($focusedField, equals: .filename)
            .accessibilityLabel("ファイル名（任意）")
            // Enter in the name field jumps to the body rather than saving, so a
            // stray Return never writes a half-written note.
            //
            // It has to go through `ui.focusRequest`, not `focusedField`: nothing
            // in the tree claims `.body` for `@FocusState` any more — the body is
            // an `NSViewRepresentable`, which `@FocusState` does not reach — so
            // writing `.body` there matches no view and focus simply stays put.
            // Measured.
            .onSubmit { ui.focusRequest = .body }
            .overlay(alignment: .leading) { filenameHint }
    }

    /// What the field shows besides the typed text: the extension that will be
    /// written, and while the name is blank, the placeholder or the name the note
    /// will be given.
    ///
    /// Not while a conversion is in flight: the reading on screen never reaches
    /// the binding (`setMarkedText` posts no change — the body's measured rule,
    /// and the field editor behaves the same), so everything here would be drawn
    /// for the pre-conversion text, under what is being typed. Same decision as
    /// the body placeholder: while the input method holds the text, step aside.
    /// `CapturePanel.reportFilenameComposition()` supplies the flag.
    private var filenameHint: some View {
        GeometryReader { proxy in
            Group {
                if ui.isFilenameComposing {
                    EmptyView()
                } else if !session.isFilenameBlank {
                    typedNameSuffix(fieldWidth: proxy.size.width)
                } else if session.isBodyBlank {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("ファイル名（任意）").font(Self.nameFont)
                        suffixText(".md")
                    }
                } else {
                    automaticNamePreview
                }
            }
            .foregroundStyle(Palette.textFaint.ui)
            .lineLimit(1)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func typedNameSuffix(fieldWidth: CGFloat) -> some View {
        let typed = Self.width(of: session.filename, in: Self.nameNSFont)
        if let suffix = NoteWriter.markdownSuffix(for: session.filename),
           typed + Self.suffixWidth <= fieldWidth {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                // Invisible, for its baseline: the suffix is in another font.
                Text(" ").font(Self.nameFont).frame(width: typed + 2)
                suffixText(suffix)
            }
        }
    }

    /// The name the note would get if it were saved now, ticking with the clock.
    private var automaticNamePreview: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            // The epoch as the start puts the ticks on whole seconds.
            TimelineView(.periodic(from: Date(timeIntervalSince1970: 0), by: 1)) { context in
                Text(NoteWriter.automaticName(at: context.date))
                    // Fixed-width digits, or ".md" would twitch every second.
                    .font(Self.nameFont.monospacedDigit())
            }
            suffixText(".md")
            Text("自動命名")
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .frame(height: 20)
                // Not a Capsule: stroked at this size its ends come out with stray
                // vertical ticks.
                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.tagBorder.ui) }
                .foregroundStyle(Palette.textSecondary.ui)
                .padding(.leading, 8)
                .fixedSize()
        }
    }

    private func suffixText(_ suffix: String) -> some View {
        Text(suffix)
            .font(.system(size: 13, design: .monospaced))
            .fixedSize()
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
                    .frame(width: min(Self.width(of: path, in: Self.pathNSFont).rounded(.up) + 1, 170))
            }
            .foregroundStyle(Palette.textSecondary.ui)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Palette.chip.ui, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(QuietButtonStyle())
        .help("保存先を変更: \(path)")
        .accessibilityLabel("保存先 \(path)")
        .accessibilityHint("保存先フォルダを変更します")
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
                Text("雑に書く。整理はあとで Claude に任せる。")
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
            .help("設定 ⌘,")
            // .help() is a tooltip, not a label — VoiceOver needs this.
            .accessibilityLabel("設定")

            stashListButton

            if let message = ui.message {
                messageView(message).padding(.leading, 6)
            }

            Spacer(minLength: 8)

            Button { env.stash() } label: {
                shortcutLabel("退避する", "⌘⇧S")
                    .foregroundStyle(hasBody ? Palette.textBody.ui : Palette.textFaint.ui)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!hasBody)
            .help("書きかけを退避してエディタを空にする")

            Button { env.save() } label: {
                shortcutLabel("保存", "⌘↩", weight: .semibold, onAccent: true)
            }
            .buttonStyle(AccentButtonStyle(height: 30, horizontalPadding: 12))
            .disabled(!hasBody)
            .help("保存先フォルダに .md として書き出す（⌘S も可）")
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
                Text("退避中")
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
        .help("退避中のメモを開く")
        .accessibilityLabel("退避中のメモ \(session.stashes.count)件")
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
                Button("元に戻す") { env.undoDiscardStash() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent.ui)
                    .fixedSize()
            }
        }
        .font(.system(size: 11))
        .help(message.text)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(message.kind == .warning ? "警告" : "通知"): \(message.text)")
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
