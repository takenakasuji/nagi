import AppKit
import NagiCore

/// The production folder picker: a modal `NSOpenPanel`.
///
/// Kept here as a thin adapter so `AppEnvironment` never touches AppKit modals
/// directly and stays testable.
@MainActor
func runNotesDirectoryPicker(startingAt current: URL?, strings: Strings) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = true
    panel.prompt = strings.choose
    panel.message = strings.chooseFolderMessage
    panel.directoryURL = current

    // An accessory app must activate itself or the panel opens behind.
    NSApp.activate(ignoringOtherApps: true)
    return panel.runModal() == .OK ? panel.url : nil
}

/// Opens the notes folder in Finder.
///
/// Creates it first: the folder is only brought into existence by the first
/// save, and revealing a path that does not exist yet does nothing at all.
@MainActor
public func revealFolderInFinder(_ url: URL) {
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    NSWorkspace.shared.activateFileViewerSelecting([url])
}

/// Sets the appearance for every window at once. `nil` is AppKit's "follow the
/// system", and it keeps following when the system changes later.
@MainActor
public func applyAppearanceToApp(_ appearance: AppearancePreference) {
    NSApp.appearance = switch appearance {
    case .system: nil
    case .light: NSAppearance(named: .aqua)
    case .dark: NSAppearance(named: .darkAqua)
    }
}

extension CaptureWindowController: CaptureWindowPresenting {}

extension HotkeyManager: GlobalHotkeyRegistering {}

/// Builds the fully wired production environment.
@MainActor
public func makeProductionEnvironment() -> AppEnvironment {
    let preferences = Preferences()
    let env = AppEnvironment(
        preferences: preferences,
        store: .defaultStore(),
        directoryPicker: {
            runNotesDirectoryPicker(
                startingAt: preferences.notesDirectory,
                strings: Strings(language: preferences.language.resolved(
                    preferredLanguages: Locale.preferredLanguages
                ))
            )
        },
        folderRevealer: revealFolderInFinder,
        appearanceApplier: applyAppearanceToApp
    )

    let window = CaptureWindowController(env: env)
    let hotkey = HotkeyManager { [weak env] in env?.toggleCaptureWindow() }
    let settings = SettingsWindowController(env: env)
    env.start(window: window, hotkey: hotkey, settings: settings)

    return env
}
