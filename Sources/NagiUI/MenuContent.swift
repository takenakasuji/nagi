import AppKit
import SwiftUI

/// The menu bar item's menu.
public struct MenuContent: View {
    let env: AppEnvironment

    public init(env: AppEnvironment) {
        self.env = env
    }

    public var body: some View {
        let strings = env.strings

        // The global hotkey is the primary way in, and it is invisible
        // everywhere else until the user opens Settings. Show it here.
        Button(strings.menuNewNote(env.hotkeyDisplay)) { env.newNote() }
        Button(strings.menuStashed) {
            env.showCaptureWindow()
            env.showStashList()
        }
        Button(strings.menuDiscard) { env.discardCurrent() }

        Divider()

        if env.hasNotesDirectory {
            Button(strings.menuReveal) { env.revealNotesDirectory() }
        } else {
            Button(strings.menuChooseFolder) { env.chooseNotesDirectory() }
        }
        Button(strings.menuSettings) { env.showSettings() }
            .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button(strings.menuQuit) { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }
}
