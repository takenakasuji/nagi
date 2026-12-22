import AppKit
import NagiCore
import Observation

/// Turns user actions into core-model transitions, and owns the app's long-lived
/// objects.
///
/// Every side effect it needs — the window, the hotkey registration, the folder
/// picker — is injected, so this orchestration is unit-tested against stubs while
/// the real implementations stay thin adapters.
@MainActor
@Observable
public final class AppEnvironment {
    public let preferences: Preferences
    public let session: DraftSession
    public let ui = CaptureUIState()

    @ObservationIgnored private let directoryPicker: DirectoryPicker
    @ObservationIgnored private let folderRevealer: FolderRevealer
    @ObservationIgnored private let appearanceApplier: AppearanceApplier
    @ObservationIgnored private let preferredLanguages: () -> [String]
    @ObservationIgnored private var window: CaptureWindowPresenting?
    @ObservationIgnored private var hotkeyRegistrar: GlobalHotkeyRegistering?
    @ObservationIgnored private var settingsWindow: SettingsWindowPresenting?

    /// Bumped when preferences change so `@Observable` views re-read the derived
    /// display values below (`Preferences` is plain storage, not observable).
    private var preferencesRevision = 0

    public init(
        preferences: Preferences,
        store: StashStore,
        directoryPicker: @escaping DirectoryPicker,
        folderRevealer: @escaping FolderRevealer,
        appearanceApplier: @escaping AppearanceApplier = { _ in },
        preferredLanguages: @escaping () -> [String] = { Locale.preferredLanguages }
    ) {
        self.preferences = preferences
        self.directoryPicker = directoryPicker
        self.folderRevealer = folderRevealer
        self.appearanceApplier = appearanceApplier
        self.preferredLanguages = preferredLanguages
        // Until a folder is configured the session points at a placeholder;
        // `save()` refuses to run while `hasNotesDirectory` is false, so nothing
        // is ever written there.
        self.session = DraftSession(
            store: store,
            notesDirectory: preferences.notesDirectory
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        )
    }

    /// Connects the injected collaborators and registers the hotkey.
    public func start(
        window: CaptureWindowPresenting,
        hotkey: GlobalHotkeyRegistering,
        settings: SettingsWindowPresenting
    ) {
        self.window = window
        self.hotkeyRegistrar = hotkey
        self.settingsWindow = settings
        applyHotkey()
    }

    // MARK: - derived display values

    public var hasNotesDirectory: Bool {
        _ = preferencesRevision
        return preferences.notesDirectory != nil
    }

    public var notesDirectoryDisplay: String {
        _ = preferencesRevision
        guard let dir = preferences.notesDirectory else { return strings.notSet }
        return (dir.path as NSString).abbreviatingWithTildeInPath
    }

    public var hotkeyDisplay: String {
        _ = preferencesRevision
        return preferences.hotkey.displayString(in: strings.language)
    }

    public var hotkeyKeycaps: [String] {
        _ = preferencesRevision
        return preferences.hotkey.keycaps(in: strings.language)
    }

    public var appearance: AppearancePreference {
        _ = preferencesRevision
        return preferences.appearance
    }

    public var language: LanguagePreference {
        _ = preferencesRevision
        return preferences.language
    }

    /// The interface text in the current language.
    var strings: Strings {
        Strings(language: language.resolved(preferredLanguages: preferredLanguages()))
    }

    /// Tells observers to re-read the derived values after preferences change
    /// outside this object.
    public func refreshPreferencesDisplay() {
        preferencesRevision += 1
    }

    // MARK: - preferences

    public func setHotkey(_ hotkey: Hotkey) {
        preferences.hotkey = hotkey
        applyHotkey()
    }

    public func setAppearance(_ appearance: AppearancePreference) {
        preferences.appearance = appearance
        applyAppearance()
        refreshPreferencesDisplay()
    }

    public func setLanguage(_ language: LanguagePreference) {
        preferences.language = language
        refreshPreferencesDisplay()
    }

    /// Applies the stored appearance. Called once the app has finished launching
    /// rather than from `start()`: the environment is built before SwiftUI has
    /// created its `NSApplication`.
    public func applyAppearance() {
        appearanceApplier(preferences.appearance)
    }

    private func applyHotkey() {
        let hotkey = preferences.hotkey
        if let hotkeyRegistrar, !hotkeyRegistrar.register(hotkey) {
            ui.warn(strings.hotkeyTaken(hotkey.displayString(in: strings.language)))
        }
        refreshPreferencesDisplay()
    }

    /// Asks for the notes folder and adopts the choice. Cancelling changes
    /// nothing.
    public func chooseNotesDirectory() {
        guard let url = directoryPicker() else { return }

        preferences.notesDirectory = url
        session.notesDirectory = url
        refreshPreferencesDisplay()
        ui.inform(strings.didSetDestination((url.path as NSString).abbreviatingWithTildeInPath))
    }

    /// Shows the notes folder in Finder — the next step of the workflow this app
    /// deliberately stops short of.
    public func revealNotesDirectory() {
        guard let url = preferences.notesDirectory else { return }
        folderRevealer(url)
    }

    /// First run: names the hotkey, which nothing else on screen reveals.
    public func introduceHotkey() {
        ui.inform(strings.hotkeyIntroduction(hotkeyDisplay))
    }

    // MARK: - window

    public func showCaptureWindow() {
        // Feedback from the previous session must not survive into this one:
        // a fresh, empty note greeting the user with "保存しました" reads as if
        // they had just saved something.
        beginAction()
        session.refreshAutomaticFilename()
        window?.show()
    }

    /// Hides the capture window, keeping whatever is in the editor as the active
    /// draft.
    ///
    /// The `suspend()` belongs here rather than in the window adapter: it is a
    /// rule about the user's text, not about AppKit, and putting it in the
    /// adapter meant every other hide path silently dropped the draft.
    public func hideCaptureWindow() {
        try? session.suspend()
        ui.isStashListVisible = false
        window?.hide()
    }

    public func toggleCaptureWindow() {
        if window?.isVisible == true {
            hideCaptureWindow()
        } else {
            showCaptureWindow()
        }
    }

    /// Opens Settings.
    ///
    /// The capture panel is `.floating` (level 3) and the settings window is a
    /// normal level-0 window, so the panel would sit on top of it no matter how
    /// the settings window is presented. Get the panel out of the way first —
    /// hiding routes through `suspend()`, so the draft is kept.
    public func showSettings() {
        hideCaptureWindow()
        settingsWindow?.show()
    }

    // MARK: - actions

    /// Clears the transient feedback a previous action left behind.
    ///
    /// The undo offer expires here too: taking back a discard long after the
    /// fact would restore something the user is no longer thinking about.
    private func beginAction() {
        ui.clearMessage()
        lastDiscarded = nil
    }

    /// ⌘Enter / ⌘S. Guides rather than failing silently: no folder → picker,
    /// unusable filename → focus the name field, and the text is never lost. A
    /// blank filename is fine: the session names the note.
    public func save() {
        beginAction()

        if !hasNotesDirectory {
            // Carry on into the save once a folder is chosen. Returning here
            // meant the user had to press ⌘Enter a second time for no reason
            // they could see.
            chooseNotesDirectory()
            guard hasNotesDirectory else {
                ui.warn(strings.chooseFolderFirst)
                return
            }
        }
        guard !session.isCurrentEmpty else {
            ui.warn(strings.noteIsEmpty)
            return
        }

        do {
            let url = try session.save()
            // Before hiding, not after: once the window is gone nothing can
            // render the message, and it lingers into the next session.
            ui.inform(strings.didSave(url.lastPathComponent))
            hideCaptureWindow()
        } catch NoteWriterError.emptyFilename {
            ui.warn(strings.unusableFilename)
            ui.focusRequest = .filename
        } catch {
            ui.warn(strings.saveFailed(error.localizedDescription))
        }
    }

    /// ⌘⇧S. Keeps the window open so the user can start the next note.
    public func stash() {
        beginAction()
        guard !session.isCurrentEmpty else {
            ui.warn(strings.nothingToStash)
            return
        }
        do {
            try session.stash()
            ui.inform(strings.didStash)
            ui.focusRequest = .body
        } catch {
            ui.warn(strings.stashFailed(error.localizedDescription))
        }
    }

    /// Loads a stashed draft. Anything already in the editor is parked rather
    /// than dropped — say so, because otherwise the swap is silent.
    public func openStash(_ id: UUID) {
        beginAction()
        let hadWorkInProgress = !session.isCurrentEmpty
        try? session.openStash(id)
        ui.isStashListVisible = false
        ui.focusRequest = .body
        if hadWorkInProgress {
            ui.inform(strings.didStashCurrent)
        }
    }

    // MARK: - stash list

    /// The highlighted row: the one last chosen, or the first when that one is
    /// gone. Derived rather than stored so it can never point at nothing.
    public var selectedStashID: UUID? {
        if let chosen = ui.chosenStashID, session.stashes.contains(where: { $0.id == chosen }) {
            return chosen
        }
        return session.stashes.first?.id
    }

    public func showStashList() {
        ui.chosenStashID = nil
        ui.isStashListVisible = true
    }

    public func toggleStashList() {
        if ui.isStashListVisible {
            ui.isStashListVisible = false
        } else {
            showStashList()
        }
    }

    public func selectStash(_ id: UUID) {
        ui.chosenStashID = id
    }

    public func perform(_ command: StashListCommand) {
        switch command {
        case .selectPrevious: moveStashSelection(by: -1)
        case .selectNext: moveStashSelection(by: 1)
        case .restore:
            if let id = selectedStashID { openStash(id) }
        case .discard:
            if let id = selectedStashID { discardStash(id) }
        case .close: ui.isStashListVisible = false
        }
    }

    private func moveStashSelection(by offset: Int) {
        let stashes = session.stashes
        guard let current = stashes.firstIndex(where: { $0.id == selectedStashID }) else { return }
        ui.chosenStashID = stashes[min(max(current + offset, 0), stashes.count - 1)].id
    }

    // MARK: - discarding

    /// The last discarded stash and where it sat, so the discard can be undone.
    /// A discarded draft exists nowhere on disk, so without this it is gone.
    private var lastDiscarded: (draft: Draft, index: Int)?

    public var canUndoDiscard: Bool { lastDiscarded != nil }

    public func discardStash(_ id: UUID) {
        ui.clearMessage()
        guard let index = session.stashes.firstIndex(where: { $0.id == id }) else { return }
        let draft = session.stashes[index]
        let wasSelected = selectedStashID == id

        try? session.discardStash(id)
        // Keep the highlight where the row was, so ⌫ can be pressed again.
        if wasSelected, !session.stashes.isEmpty {
            ui.chosenStashID = session.stashes[min(index, session.stashes.count - 1)].id
        }
        lastDiscarded = (draft, index)
        ui.inform(strings.didDelete(
            draft.firstBodyLine ?? draft.trimmedFilename ?? strings.emptyNote
        ))
    }

    public func undoDiscardStash() {
        guard let (draft, index) = lastDiscarded else { return }
        lastDiscarded = nil
        try? session.restoreStash(draft, at: index)
        ui.inform(strings.didUndoDelete)
    }

    public func discardCurrent() {
        beginAction()
        try? session.discardCurrent()
        ui.focusRequest = .body
    }

    /// Menu "新規メモ": park anything in progress rather than dropping it, then
    /// open a clean editor.
    public func newNote() {
        let hadWorkInProgress = !session.isCurrentEmpty
        if hadWorkInProgress {
            try? session.stash()
        }
        showCaptureWindow()
        // After showing: showCaptureWindow() clears stale feedback.
        if hadWorkInProgress {
            ui.inform(strings.didStashCurrent)
        }
    }
}
