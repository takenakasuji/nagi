import AppKit
import NagiCore
import SwiftUI

/// Owns the settings window.
///
/// Nagi does not use SwiftUI's `Settings` scene. For an `.accessory` app,
/// clicking a menu bar item never activates the app, and neither `SettingsLink`
/// nor `openSettings()` activates it on our behalf — the window is created and
/// `isVisible`, but stays behind the app the user was actually using, which
/// reads as "nothing happened". Owning the window lets us activate and front it
/// explicitly, the same way `CaptureWindowController` already does.
/// A settings window that can be dismissed from the keyboard.
///
/// Without this it could only be closed by clicking its red button: ⌘W is never
/// dispatched (no File menu exists) and Escape has nowhere to go. The matching
/// rules live in ``SettingsKeyBinding`` as a pure function so they are tested
/// without a window.
final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if SettingsKeyBinding.closes(for: event) {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Escape. Reaches here through the responder chain — while the hotkey
    /// recorder is armed it consumes Escape first, to cancel recording.
    override func cancelOperation(_ sender: Any?) {
        close()
    }
}

@MainActor
public final class SettingsWindowController: SettingsWindowPresenting {
    private(set) var window: NSWindow?
    private let env: AppEnvironment

    public init(env: AppEnvironment) {
        self.env = env
    }

    public func show() {
        let window = window ?? makeWindow()
        self.window = window
        // The language may have changed since the window was made.
        window.title = env.strings.settings

        if !window.isVisible {
            window.center()
        }

        // Order matters: activate the app first, then front the window, or the
        // window is fronted within an app that is still in the background.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 380),
            // Leaving .miniaturizable and .resizable out renders those buttons
            // dimmed, which is what a settings window should look like.
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // `show()` sets the title for VoiceOver, but `SettingsView` draws it: where
        // the system puts a title differs between macOS versions.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Palette.windowBackground
        window.isReleasedWhenClosed = false
        // A normal level is right here: unlike the capture panel, Settings is
        // not a transient overlay and should not float above other apps.
        window.level = .normal

        let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: [.titled]).height
        let host = NSHostingController(
            rootView: SettingsView(titleBarHeight: titleBarHeight).environment(env)
        )
        // The window cannot be resized, and its content grows when an error or
        // a hint appears (a failed login-item registration, "修飾キーが必要です").
        // Sizing it once at creation clipped those messages; let the window
        // follow its content instead. That takes a content view *controller*: an
        // `NSHostingView` with the same option leaves the window's size alone.
        host.sizingOptions = [.preferredContentSize]
        // The content draws its own title bar row, so it must start at the top.
        host.safeAreaRegions = []
        window.contentViewController = host
        return window
    }
}
