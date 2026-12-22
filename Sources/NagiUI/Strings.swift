import Foundation
import NagiCore

/// One piece of interface text in every supported language.
struct Localized {
    let japanese: String
    let english: String

    init(_ japanese: String, _ english: String) {
        self.japanese = japanese
        self.english = english
    }

    func callAsFunction(_ language: AppLanguage) -> String {
        switch language {
        case .japanese: japanese
        case .english: english
        }
    }
}

/// All of the app's fixed text.
///
/// A table in code rather than `.lproj` files: a missing translation does not
/// compile, the language can change while the app runs, and there is no resource
/// bundle for `scripts/build-app.sh` to place and sign.
///
/// 退避 is "stash". The list ("退避中" / "Stashed") and the action ("退避する" /
/// "Stash") are worded apart in both languages.
struct StringTable {
    // Shared
    let settings = Localized("設定", "Settings")
    let close = Localized("閉じる", "Close")
    let restore = Localized("戻す", "Restore")
    let delete = Localized("削除", "Delete")
    let warning = Localized("警告", "Warning")
    let notice = Localized("通知", "Notice")
    let changeFolderHint = Localized("保存先フォルダを変更します", "Changes the folder notes are saved to")
    let notSet = Localized("未設定", "Not set")

    // Header and body
    let filenamePlaceholder = Localized("ファイル名（任意）", "File name (optional)")
    let automaticName = Localized("{自動命名}", "{auto-named}")
    let bodyPlaceholder = Localized(
        "雑に書く。整理はあとで Claude に任せる。",
        "Write it rough. Let Claude tidy it up later."
    )

    // Footer
    let stashed = Localized("退避中", "Stashed")
    let openStashedHelp = Localized("退避中のメモを開く", "Show stashed notes")
    let stash = Localized("退避する", "Stash")
    let stashHelp = Localized("書きかけを退避してエディタを空にする", "Set this note aside and clear the editor")
    let save = Localized("保存", "Save")
    let saveHelp = Localized(
        "保存先フォルダに .md として書き出す（⌘S も可）",
        "Write a .md file to your folder (⌘S works too)"
    )
    let undo = Localized("元に戻す", "Undo")

    // Stash list
    let stashedNotes = Localized("退避中のメモ", "Stashed notes")
    let noStashedNotes = Localized("退避中のメモはありません", "No stashed notes")
    let howToStash = Localized("⌘⇧S で書きかけを退避できます", "Press ⌘⇧S to set a note aside")
    let select = Localized("選択", "Select")
    let restoreHelp = Localized("エディタに戻す ↩", "Restore to the editor ↩")
    let untitled = Localized("無題", "Untitled")
    let noBody = Localized("本文なし", "No text")
    let emptyNote = Localized("(空のメモ)", "(empty note)")

    // Messages
    let chooseFolderFirst = Localized("先に保存先フォルダを選んでください", "Choose a folder to save to first")
    let noteIsEmpty = Localized("メモが空です", "The note is empty")
    let unusableFilename = Localized("このファイル名は使えません", "This file name can't be used")
    let nothingToStash = Localized("退避するものがありません", "Nothing to stash")
    let didStash = Localized("退避しました", "Stashed")
    let didStashCurrent = Localized("編集中のメモは退避しました", "Your current note was stashed")
    let didUndoDelete = Localized("削除を取り消しました", "Deletion undone")

    // Settings
    let destination = Localized("保存先", "Save to")
    let destinationDetail = Localized(
        "Obsidian の Vault や Claude Code の作業フォルダなど",
        "Such as an Obsidian vault or a Claude Code working folder"
    )
    let hotkey = Localized("呼び出しホットキー", "Global hotkey")
    let hotkeyDetail = Localized("クリックして新しいキーを入力", "Click to record a new shortcut")
    let hotkeyNeedsModifier = Localized("修飾キーが必要です", "Include a modifier key")
    let pressKeys = Localized("キーを押してください…", "Press keys…")
    let resetToDefault = Localized("既定に戻す", "Reset to default")
    let appearance = Localized("外観", "Appearance")
    let light = Localized("ライト", "Light")
    let dark = Localized("ダーク", "Dark")
    let languageTitle = Localized("言語", "Language")
    let system = Localized("システム", "System")
    let launchAtLogin = Localized("ログイン時に起動", "Launch at login")
    let appliedImmediately = Localized("変更はすぐに反映されます", "Changes apply immediately")

    // Folder picker
    let choose = Localized("選択", "Choose")
    let chooseFolderMessage = Localized(
        "メモを保存するフォルダを選んでください",
        "Choose a folder to save your notes in"
    )

    // Menu
    let menuStashed = Localized("退避した下書き", "Stashed Notes")
    let menuDiscard = Localized("編集中のメモを破棄", "Discard Current Note")
    let menuReveal = Localized("保存先を Finder で開く", "Show Notes Folder in Finder")
    let menuChooseFolder = Localized("保存先フォルダを選ぶ…", "Choose Notes Folder…")
    let menuSettings = Localized("設定…", "Settings…")
    let menuQuit = Localized("Nagi を終了", "Quit Nagi")
}

/// The interface text in one language: `strings.save`, `strings.didSave("a.md")`.
///
/// Read it from `AppEnvironment.strings` inside a view's `body`, so the view
/// redraws when the language changes.
@dynamicMemberLookup
struct Strings {
    let language: AppLanguage

    private static let table = StringTable()

    subscript(dynamicMember key: KeyPath<StringTable, Localized>) -> String {
        Self.table[keyPath: key](language)
    }

    private func pick(_ japanese: String, _ english: String) -> String {
        Localized(japanese, english)(language)
    }

    func didSave(_ name: String) -> String { pick("保存しました: \(name)", "Saved: \(name)") }
    func saveFailed(_ reason: String) -> String {
        pick("保存できませんでした: \(reason)", "Couldn't save: \(reason)")
    }
    func stashFailed(_ reason: String) -> String {
        pick("退避できませんでした: \(reason)", "Couldn't stash: \(reason)")
    }
    func settingFailed(_ reason: String) -> String {
        pick("設定できませんでした: \(reason)", "Couldn't change this: \(reason)")
    }
    func didDelete(_ note: String) -> String { pick("「\(note)」を削除しました", "Deleted “\(note)”") }
    func deleteNote(_ note: String) -> String { pick("「\(note)」を削除", "Delete “\(note)”") }
    func restoreNote(_ note: String) -> String { pick("「\(note)」を戻す", "Restore “\(note)”") }
    func destinationLabel(_ path: String) -> String { pick("保存先 \(path)", "Save to \(path)") }
    func didSetDestination(_ path: String) -> String { pick("保存先: \(path)", "Saving to: \(path)") }
    func changeDestination(_ path: String) -> String {
        pick("保存先を変更: \(path)", "Change folder: \(path)")
    }
    func stashedCount(_ count: Int) -> String {
        pick("退避中のメモ \(count)件", count == 1 ? "1 stashed note" : "\(count) stashed notes")
    }
    func hotkeyTaken(_ keys: String) -> String {
        pick("ホットキー \(keys) は他のアプリが使用中です", "Another app is using the hotkey \(keys)")
    }
    func hotkeyLabel(_ keys: String) -> String { pick("ホットキー \(keys)", "Hotkey \(keys)") }
    func hotkeyIntroduction(_ keys: String) -> String {
        pick("\(keys) でいつでも呼び出せます", "Press \(keys) anytime to open Nagi")
    }
    func menuNewNote(_ keys: String) -> String { pick("新規メモ（\(keys)）", "New Note (\(keys))") }

    func relativeTime(from date: Date, to now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: pick("ja_JP", "en_US"))
        formatter.unitsStyle = .full
        // "昨日" rather than "1 日前".
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
