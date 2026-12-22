import AppKit
import NagiCore
import NagiUI
import SwiftUI

/// The app entry point. Everything substantive lives in `NagiUI` and `NagiCore`
/// so it can be unit-tested; this file only declares the scenes and hands off.
@main
struct NagiApp: App {
    @State private var env = AppDelegate.environment

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Nagi", systemImage: "wind") {
            MenuContent(env: env)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Handles the parts of launch that SwiftUI's lifecycle doesn't cover.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The single wired-up environment, shared with the scenes above.
    @MainActor static let environment = makeProductionEnvironment()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Belt and braces alongside LSUIElement: no Dock icon, no app switcher.
        NSApp.setActivationPolicy(.accessory)

        // First run has nowhere to save; ask once rather than failing at ⌘Enter.
        let env = AppDelegate.environment
        env.applyAppearance()
        if !env.hasNotesDirectory {
            env.chooseNotesDirectory()
            // Choosing a folder used to be the whole of first run: the panel
            // closed and nothing else happened, leaving no way to discover the
            // hotkey the app is driven by. Open the window once and name it.
            if env.hasNotesDirectory {
                env.showCaptureWindow()
                env.introduceHotkey()
            }
        }
    }

    /// Don't lose unsaved text if the user quits with the window open.
    func applicationWillTerminate(_ notification: Notification) {
        AppDelegate.environment.hideCaptureWindow()
    }
}
