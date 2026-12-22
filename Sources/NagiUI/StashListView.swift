import NagiCore
import SwiftUI

/// The list of parked drafts ("退避中のメモ"), newest first, as a floating panel.
///
/// Keyboard handling is not here: focus stays in the editor while the list is
/// open, so `CapturePanel` takes the keys and `AppEnvironment.perform` acts on
/// them. This view draws the result and handles the pointer.
struct StashListView: View {
    let session: DraftSession

    @Environment(AppEnvironment.self) private var env

    /// Where the pointer was when a hover last chose a row. Scrolling to follow
    /// the arrow keys slides rows under a pointer that has not moved, and that
    /// must not take the selection back.
    @State private var lastPointer = NSEvent.mouseLocation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("退避中のメモ")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textSecondary.ui)
                .padding(.horizontal, 10)
                .padding(.top, 7)
                .padding(.bottom, 8)

            if session.stashes.isEmpty {
                emptyState
            } else {
                // As tall as its rows, scrolling only once they do not fit.
                ViewThatFits(in: .vertical) {
                    rows
                    scrollingRows
                }
            }

            Hairline().padding(.top, 6)
            keyHints
        }
        .padding(6)
        .background(Palette.surface.ui, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Palette.popoverBorder.ui)
                .allowsHitTesting(false)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 16, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("退避中のメモ")
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("退避中のメモはありません")
            Text("⌘⇧S で書きかけを退避できます")
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.textSecondary.ui)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var scrollingRows: some View {
        ScrollViewReader { proxy in
            ScrollView { rows }
                .onChange(of: env.selectedStashID) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
        }
    }

    private var rows: some View {
        VStack(spacing: 2) {
            ForEach(session.stashes) { draft in
                StashRow(
                    draft: draft,
                    isSelected: draft.id == env.selectedStashID,
                    onOpen: { env.openStash(draft.id) },
                    onDiscard: { env.discardStash(draft.id) }
                )
                .onHover { inside in
                    let pointer = NSEvent.mouseLocation
                    guard inside, pointer != lastPointer else { return }
                    lastPointer = pointer
                    env.selectStash(draft.id)
                }
                .id(draft.id)
            }
        }
    }

    private var keyHints: some View {
        HStack(spacing: 15) {
            Text("\(Image(systemName: "arrow.up"))\(Image(systemName: "arrow.down")) 選択")
            Text("\(Image(systemName: "return")) 戻す")
            Text("\(Image(systemName: "delete.left")) 削除")
            Text("esc 閉じる")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.textSecondary.ui)
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }
}

private struct StashRow: View {
    let draft: Draft
    let isSelected: Bool
    let onOpen: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // A real Button rather than .onTapGesture, so the row exposes an
            // action to VoiceOver.
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(draft.listTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary.ui)
                        Text(Self.relativeFormatter.localizedString(
                            for: draft.updatedAt, relativeTo: Date()
                        ))
                        .font(.system(size: 11))
                        .fixedSize()
                    }
                    Text(draft.listPreview)
                        .font(.system(size: 12))
                }
                .foregroundStyle(Palette.textSecondary.ui)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: "削除", onDiscard)

            if isSelected {
                Button(role: .destructive, action: onDiscard) {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.textSecondary.ui)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(QuietButtonStyle())
                .help("削除 ⌫")
                .accessibilityLabel("「\(draft.listTitle)」を削除")

                Button(action: onOpen) {
                    HStack(spacing: 6) {
                        Text("戻す").font(.system(size: 12, weight: .semibold))
                        Text("↩").font(.system(size: 11)).opacity(0.75)
                    }
                    .fixedSize()
                }
                .buttonStyle(AccentButtonStyle(height: 26, horizontalPadding: 9))
                .help("エディタに戻す ↩")
                .accessibilityLabel("「\(draft.listTitle)」を戻す")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            isSelected ? Palette.selection.ui : .clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
        .contextMenu {
            Button("戻す", action: onOpen)
            Button("削除", role: .destructive, action: onDiscard)
        }
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.unitsStyle = .full
        // "昨日" rather than "1 日前".
        formatter.dateTimeStyle = .named
        return formatter
    }()
}
