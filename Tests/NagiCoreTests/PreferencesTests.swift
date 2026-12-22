import Foundation
import Testing
@testable import NagiCore

@Suite("Preferences")
struct PreferencesTests {
    /// Preferences backed by an isolated defaults domain.
    private func withPreferences<T>(_ body: (Preferences) throws -> T) throws -> T {
        let suiteName = "NagiPreferencesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        return try body(Preferences(defaults: defaults))
    }

    @Test("既定のホットキーは ⌥Space")
    func defaultHotkeyIsOptionSpace() throws {
        try withPreferences { prefs in
            #expect(prefs.hotkey == Hotkey.defaultHotkey)
            #expect(prefs.hotkey.keyCode == 49)          // space
            #expect(prefs.hotkey.carbonModifiers == 2048) // optionKey
        }
    }

    @Test("ホットキーを保存して読み戻せる")
    func hotkeyRoundTrips() throws {
        try withPreferences { prefs in
            prefs.hotkey = Hotkey(keyCode: 45, carbonModifiers: 256) // ⌘N
            #expect(prefs.hotkey == Hotkey(keyCode: 45, carbonModifiers: 256))
        }
    }

    @Test("保存先は既定では未設定")
    func notesDirectoryStartsUnset() throws {
        try withPreferences { prefs in
            #expect(prefs.notesDirectory == nil)
        }
    }

    @Test("保存先を保存して読み戻せる")
    func notesDirectoryRoundTrips() throws {
        try withPreferences { prefs in
            let dir = URL(fileURLWithPath: "/tmp/nagi-notes", isDirectory: true)
            prefs.notesDirectory = dir

            #expect(prefs.notesDirectory?.standardizedFileURL.path == dir.standardizedFileURL.path)
        }
    }

    @Test("保存先はクリアできる")
    func notesDirectoryCanBeCleared() throws {
        try withPreferences { prefs in
            prefs.notesDirectory = URL(fileURLWithPath: "/tmp/x", isDirectory: true)
            prefs.notesDirectory = nil

            #expect(prefs.notesDirectory == nil)
        }
    }

    @Test("外観の既定はシステム追従で、保存して読み戻せる")
    func appearanceRoundTrips() throws {
        try withPreferences { prefs in
            #expect(prefs.appearance == .system)
            for choice in [AppearancePreference.dark, .light, .system] {
                prefs.appearance = choice
                #expect(prefs.appearance == choice)
            }
        }
    }

    @Test("言語の既定はシステム追従で、保存して読み戻せる")
    func languageRoundTrips() throws {
        try withPreferences { prefs in
            #expect(prefs.language == .system)
            for choice in [LanguagePreference.english, .japanese, .system] {
                prefs.language = choice
                #expect(prefs.language == choice)
            }
        }
    }

    @Test("システム追従は、優先言語のうち対応する最初のもの。なければ英語")
    func systemLanguageResolution() {
        func resolve(_ languages: [String]) -> AppLanguage {
            LanguagePreference.system.resolved(preferredLanguages: languages)
        }
        #expect(resolve(["ja-JP", "en-US"]) == .japanese)
        #expect(resolve(["en-GB", "ja-JP"]) == .english)
        #expect(resolve(["fr-FR", "ja-JP"]) == .japanese)
        #expect(resolve(["fr-FR"]) == .english)
        #expect(resolve([]) == .english)
        // "jam"（ジャマイカ・クレオール語）は前方一致だと日本語に化ける
        #expect(resolve(["jam-JM"]) == .english)
    }

    @Test("言語を選んだら、システムの言語に関係なくそれになる")
    func explicitLanguageWins() {
        #expect(LanguagePreference.english.resolved(preferredLanguages: ["ja-JP"]) == .english)
        #expect(LanguagePreference.japanese.resolved(preferredLanguages: ["en-US"]) == .japanese)
    }

    @Test("テンキーの表示名は言語に従う")
    func keypadNamesFollowLanguage() {
        #expect(Hotkey.keyName(for: 82, in: .english) == "Keypad 0")
        #expect(Hotkey(keyCode: 76, carbonModifiers: 256).displayString(in: .english) == "⌘Keypad Enter")
    }

    @Test("キーキャップは修飾キーとキーに分かれる")
    func hotkeyKeycaps() {
        #expect(Hotkey.defaultHotkey.keycaps(in: .japanese) == ["⌥", "Space"])
        #expect(Hotkey(keyCode: 45, carbonModifiers: 256 | 512).keycaps(in: .japanese) == ["⇧", "⌘", "N"])
    }

    @Test("ファンクションキーの表示名")
    func functionKeyNames() {
        #expect(Hotkey.keyName(for: 122, in: .japanese) == "F1")
        #expect(Hotkey.keyName(for: 111, in: .japanese) == "F12")
        #expect(Hotkey.keyName(for: 106, in: .japanese) == "F16")
        #expect(Hotkey.keyName(for: 90, in: .japanese) == "F20")
    }

    @Test("矢印・編集キーの表示名")
    func navigationKeyNames() {
        #expect(Hotkey.keyName(for: 123, in: .japanese) == "←")
        #expect(Hotkey.keyName(for: 126, in: .japanese) == "↑")
        #expect(Hotkey.keyName(for: 51, in: .japanese) == "Delete")
        #expect(Hotkey.keyName(for: 115, in: .japanese) == "Home")
        #expect(Hotkey.keyName(for: 121, in: .japanese) == "PageDown")
    }

    @Test("テンキーの表示名")
    func keypadKeyNames() {
        #expect(Hotkey.keyName(for: 82, in: .japanese) == "テンキー0")
        #expect(Hotkey.keyName(for: 92, in: .japanese) == "テンキー9")
        #expect(Hotkey.keyName(for: 76, in: .japanese) == "テンキーEnter")
        #expect(Hotkey.keyName(for: 75, in: .japanese) == "テンキー/")
    }

    @Test("記号キーの表示名")
    func punctuationKeyNames() {
        #expect(Hotkey.keyName(for: 43, in: .japanese) == ",")
        #expect(Hotkey.keyName(for: 47, in: .japanese) == ".")
        #expect(Hotkey.keyName(for: 27, in: .japanese) == "-")
    }

    @Test("未知のキーコードでも空にはならない")
    func unknownKeyStillRenders() {
        #expect(Hotkey.keyName(for: 9999, in: .japanese) == "Key9999")
    }

    @Test("ホットキーの表示文字列が読める形になる")
    func hotkeyDisplayString() {
        #expect(Hotkey(keyCode: 49, carbonModifiers: 2048).displayString(in: .japanese) == "⌥Space")
        #expect(Hotkey(keyCode: 45, carbonModifiers: 256).displayString(in: .japanese) == "⌘N")
        // Modifiers are shown in the conventional macOS order: ⌃⌥⇧⌘
        #expect(Hotkey(keyCode: 49, carbonModifiers: 256 | 2048 | 512 | 4096).displayString(in: .japanese)
                == "⌃⌥⇧⌘Space")
    }
}
