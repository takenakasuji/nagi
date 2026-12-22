import AppKit
import NagiCore
import ServiceManagement
import SwiftUI

public struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env

    /// Height of the window's title bar, which this view draws under.
    private let titleBarHeight: CGFloat

    init(titleBarHeight: CGFloat) {
        self.titleBarHeight = titleBarHeight
    }

    @State private var isRecordingHotkey = false
    @State private var isMissingModifier = false
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    private var strings: Strings { env.strings }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(strings.settings)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.textPrimary.ui)
                .frame(maxWidth: .infinity)
                .frame(height: titleBarHeight)
                .accessibilityAddTraits(.isHeader)
            Hairline()

            VStack(spacing: 0) {
                SettingsRow(strings.destination, detail: strings.destinationDetail) {
                    directoryButton
                }
                rowSeparator
                SettingsRow(
                    strings.hotkey,
                    detail: isMissingModifier ? strings.hotkeyNeedsModifier : strings.hotkeyDetail,
                    isWarning: isMissingModifier
                ) {
                    HotkeyRecorder(
                        isRecording: $isRecordingHotkey,
                        isMissingModifier: $isMissingModifier,
                        keycaps: env.hotkeyKeycaps,
                        onCapture: { env.setHotkey($0) }
                    )
                    Button { env.setHotkey(.defaultHotkey) } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.textSecondary.ui)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .help(strings.resetToDefault)
                    .accessibilityLabel(strings.resetToDefault)
                }
                rowSeparator
                SettingsRow(strings.appearance) {
                    SegmentedPicker(
                        label: strings.appearance,
                        options: [
                            (AppearancePreference.system, strings.system),
                            (.light, strings.light),
                            (.dark, strings.dark),
                        ],
                        selection: Binding(
                            get: { env.appearance },
                            set: { env.setAppearance($0) }
                        )
                    )
                }
                rowSeparator
                SettingsRow(strings.languageTitle) {
                    SegmentedPicker(
                        label: strings.languageTitle,
                        // Each language in its own words, so it can be found from
                        // the other one.
                        options: [
                            (LanguagePreference.system, strings.system),
                            (.japanese, "日本語"),
                            (.english, "English"),
                        ],
                        selection: Binding(
                            get: { env.language },
                            set: { env.setLanguage($0) }
                        )
                    )
                }
                rowSeparator
                SettingsRow(strings.launchAtLogin, detail: loginItemError.map(strings.settingFailed), isWarning: true) {
                    Toggle(strings.launchAtLogin, isOn: $launchesAtLogin)
                        .labelsHidden()
                        .toggleStyle(AccentToggleStyle())
                        .onChange(of: launchesAtLogin) { _, enabled in
                            setLaunchAtLogin(enabled)
                        }
                }
            }
            .background(Palette.surface.ui, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Palette.groupBorder.ui)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            Text(strings.appliedImmediately)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textSecondary.ui)
                .padding(.horizontal, 36)
                .padding(.top, 13)
                .padding(.bottom, 22)
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.windowBackground.ui)
    }

    private var rowSeparator: some View {
        Hairline().padding(.leading, 16)
    }

    private var directoryButton: some View {
        Button { env.chooseNotesDirectory() } label: {
            HStack(spacing: 7) {
                Image(systemName: "folder")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.accent.ui)
                Text(env.notesDirectoryDisplay)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(env.hasNotesDirectory ? Palette.textPrimary.ui : Palette.textFaint.ui)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.textSecondary.ui)
            }
            .settingsControl()
        }
        .buttonStyle(QuietButtonStyle())
        .help(env.notesDirectoryDisplay)
        .accessibilityLabel(strings.destinationLabel(env.notesDirectoryDisplay))
        .accessibilityHint(strings.changeFolderHint)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            // Registration fails for an unsigned or non-/Applications build;
            // report it rather than silently flipping the switch back.
            loginItemError = error.localizedDescription
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

/// One line of the settings group: what it is on the left, its control on the
/// right.
private struct SettingsRow<Control: View>: View {
    let title: String
    let detail: String?
    let isWarning: Bool
    let control: Control

    @Environment(AppEnvironment.self) private var env

    init(
        _ title: String,
        detail: String? = nil,
        isWarning: Bool = false,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.detail = detail
        self.isWarning = isWarning
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary.ui)
                if let detail {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if isWarning {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Palette.warning.ui)
                                .accessibilityLabel(env.strings.warning)
                        }
                        Text(detail)
                            .foregroundStyle(Palette.textSecondary.ui)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 12))
                }
            }
            .frame(minWidth: 200, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) { control }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
    }
}

private extension View {
    /// The bordered, 30pt-high surface shared by the settings buttons.
    func settingsControl(horizontalPadding: CGFloat = 10) -> some View {
        padding(.horizontal, horizontalPadding)
            .frame(height: 30)
            .background(Palette.chip.ui, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.controlBorder.ui)
            }
    }
}

/// One choice out of a few. Hand-drawn because the native segmented control takes
/// its colours from the system accent.
private struct SegmentedPicker<Option: Hashable>: View {
    let label: String
    let options: [(value: Option, title: String)]
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Palette.textPrimary.ui : Palette.textSecondary.ui)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Palette.segmentSelection.ui)
                                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Palette.disabledFill.ui, in: RoundedRectangle(cornerRadius: 8))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Click to arm, then press a combination. Captures the next key-down while
/// armed, using a local monitor so the keystroke never reaches the text system.
private struct HotkeyRecorder: View {
    @Binding var isRecording: Bool
    /// Whether the last key press was refused for lack of a modifier, shown by the row this sits in.
    @Binding var isMissingModifier: Bool
    let keycaps: [String]
    let onCapture: (Hotkey) -> Void

    @Environment(AppEnvironment.self) private var env
    @State private var monitor: Any?
    /// The window that was key when recording started. Events aimed anywhere
    /// else are left alone — see `startMonitor`.
    @State private var armedWindow: NSWindow?

    var body: some View {
        Button { isRecording.toggle() } label: {
            HStack(spacing: 4) {
                if isRecording {
                    Text(env.strings.pressKeys)
                        .foregroundStyle(Palette.textSecondary.ui)
                        .padding(.horizontal, 5)
                } else {
                    ForEach(keycaps, id: \.self) { key in
                        Text(key)
                            .foregroundStyle(Palette.textPrimary.ui)
                            .padding(.horizontal, 7)
                            .frame(minWidth: 24, minHeight: 20, maxHeight: 20)
                            .background(Palette.keycap.ui, in: RoundedRectangle(cornerRadius: 5))
                    }
                }
            }
            .font(.system(size: 12))
            .fixedSize()
            .settingsControl(horizontalPadding: 6)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel(isRecording ? env.strings.pressKeys : env.strings.hotkeyLabel(keycaps.joined()))
        .onChange(of: isRecording) { _, recording in
            if recording { startMonitor() } else { stopMonitor() }
        }
        .onDisappear(perform: stopMonitor)
    }

    private func startMonitor() {
        isMissingModifier = false
        armedWindow = NSApp.keyWindow

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // A local monitor sees every key press in the whole app, and
            // swallowing one starves the rest of the app of it. Without this
            // guard, arming the recorder and then summoning the capture window
            // (e.g. by pressing the current hotkey) leaves that window unable to
            // accept a single character — it just looks frozen.
            guard let armedWindow, event.window === armedWindow else {
                isRecording = false
                return event
            }

            // Esc cancels recording without changing the binding.
            if event.keyCode == 53 {
                isRecording = false
                return nil
            }

            let carbon = Self.carbonModifiers(from: event.modifierFlags)
            guard carbon != 0 else {
                isMissingModifier = true
                return nil  // swallow, stay armed
            }

            onCapture(Hotkey(keyCode: UInt32(event.keyCode), carbonModifiers: carbon))
            isRecording = false
            return nil
        }
    }

    private func stopMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        armedWindow = nil
        isMissingModifier = false
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= Hotkey.cmdKey }
        if flags.contains(.shift) { carbon |= Hotkey.shiftKey }
        if flags.contains(.option) { carbon |= Hotkey.optionKey }
        if flags.contains(.control) { carbon |= Hotkey.controlKey }
        return carbon
    }
}
