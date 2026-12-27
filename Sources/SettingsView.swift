import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var store: Store
    @ObservedObject var settings: Settings
    var onBack: () -> Void

    @State private var recording = false
    @State private var monitor: Any?
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var info: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { onBack() } label: { Label(t("back"), systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .frame(width: 90, alignment: .leading)
                Spacer()
                Text(t("settings")).font(.headline)
                Spacer()
                Color.clear.frame(width: 90, height: 1)
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    dataSection
                    suggestSection
                    hotkeySection
                    generalSection
                    appearanceSection
                    languageSection
                    if let i = info {
                        Text(i).font(.system(size: 12)).foregroundStyle(Color.theme)
                    }
                }
                .padding(16)
            }
        }
        .onDisappear { stopRecording() }
    }

    var dataSection: some View {
        GroupBox(label: Text(t("sec_data")).font(.subheadline.bold())) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("data_note")).font(.system(size: 11)).foregroundStyle(.secondary)
                Text(Store.dataFile.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled)
                HStack {
                    Button(t("export")) { info = DataTransfer.exportFile(store) }
                    Button(t("import")) { info = DataTransfer.importFile(store) }
                    Spacer()
                    Button(t("open_finder")) {
                        NSWorkspace.shared.activateFileViewerSelecting([Store.dataFile])
                    }
                }
                .disabled(store.isLoading)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var hotkeySection: some View {
        GroupBox(label: Text(t("sec_hotkey")).font(.subheadline.bold())) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(t("toggle_panel"))
                    Spacer()
                    Button(recording ? t("press_keys") : settings.hotkeyLabel) {
                        recording ? stopRecording() : startRecording()
                    }
                    .font(.system(size: 13, design: .monospaced))
                    Button(t("reset")) { settings.resetHotkey() }
                }
                Text(t("hotkey_hint")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var generalSection: some View {
        GroupBox(label: Text(t("sec_general")).font(.subheadline.bold())) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(t("bg"), isOn: $settings.runInBackground)
                if !settings.runInBackground {
                    Text(t("bg_desc")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Toggle(t("hide_icon"), isOn: $settings.hideMenuIcon)
                if settings.hideMenuIcon {
                    Text(t("hide_icon_desc")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Toggle(t("login"), isOn: Binding(
                    get: { loginEnabled },
                    set: { v in
                        do {
                            if v { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                            info = nil
                        } catch {
                            info = error.localizedDescription
                        }
                        loginEnabled = SMAppService.mainApp.status == .enabled
                    }))
                Text(t("login_desc")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var suggestSection: some View {
        GroupBox(label: Text(t("sec_suggest")).font(.subheadline.bold())) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("suggest_desc")).font(.system(size: 11)).foregroundStyle(.secondary)
                CodeEditor(text: $settings.placeholderRules)
                    .frame(height: 110)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
                Button(t("clear_recent")) {
                    PlaceholderMemory.clearRecent()
                    info = t("recent_cleared")
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var appearanceSection: some View {
        GroupBox(label: Text(t("sec_appearance")).font(.subheadline.bold())) {
            VStack(alignment: .leading, spacing: 10) {
                Picker(t("sec_appearance"), selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text(t("appearance_\($0.rawValue)")).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack(spacing: 10) {
                    Text(t("accent"))
                    Spacer()
                    ForEach(Accent.allCases) { a in
                        Button { settings.accent = a } label: {
                            Circle()
                                .fill(a.color)
                                .frame(width: 18, height: 18)
                                .padding(3)
                                .overlay(Circle().stroke(settings.accent == a ? a.color : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .help(t("accent_\(a.rawValue)"))
                        .accessibilityLabel(t("accent_\(a.rawValue)"))
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var languageSection: some View {
        GroupBox(label: Text(t("sec_lang")).font(.subheadline.bold())) {
            Picker(t("language"), selection: $settings.language) {
                Text("Bahasa Indonesia").tag(Lang.idn)
                Text("English").tag(Lang.en)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(6)
        }
    }

    // MARK: actions

    func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            self.handle(e)
            return nil
        }
    }

    func stopRecording() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }

    func handle(_ e: NSEvent) {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if Int(e.keyCode) == kVK_Escape && flags.isEmpty { stopRecording(); return }
        var mods = 0
        if flags.contains(.command) { mods |= cmdKey }
        if flags.contains(.shift) { mods |= shiftKey }
        if flags.contains(.option) { mods |= optionKey }
        if flags.contains(.control) { mods |= controlKey }
        if mods == 0 { info = t("need_modifier"); return }
        settings.hotkeyCode = Int(e.keyCode)
        settings.hotkeyMods = mods
        settings.hotkeyLabel = modSymbols(flags) + keyName(e)
        info = nil
        stopRecording()
    }
}
