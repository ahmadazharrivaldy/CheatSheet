import SwiftUI
import Carbon.HIToolbox

// MARK: - Settings

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var hotkeyCode: Int { didSet { d.set(hotkeyCode, forKey: "hotkeyCode") } }
    @Published var hotkeyMods: Int { didSet { d.set(hotkeyMods, forKey: "hotkeyMods") } }
    @Published var hotkeyLabel: String { didSet { d.set(hotkeyLabel, forKey: "hotkeyLabel") } }
    @Published var runInBackground: Bool { didSet { d.set(runInBackground, forKey: "runInBackground") } }
    @Published var hideMenuIcon: Bool { didSet { d.set(hideMenuIcon, forKey: "hideMenuIcon") } }
    @Published var language: Lang { didSet { d.set(language.rawValue, forKey: "language") } }
    @Published var placeholderRules: String { didSet { d.set(placeholderRules, forKey: "placeholderRules") } }

    @Published var appearance: Appearance { didSet { d.set(appearance.rawValue, forKey: "appearance") } }
    @Published var accent: Accent { didSet { d.set(accent.rawValue, forKey: "accent") } }

    init() {
        hotkeyCode = d.object(forKey: "hotkeyCode") as? Int ?? kVK_Space
        hotkeyMods = d.object(forKey: "hotkeyMods") as? Int ?? (controlKey | optionKey)
        hotkeyLabel = d.string(forKey: "hotkeyLabel") ?? "⌃⌥Space"
        runInBackground = d.object(forKey: "runInBackground") as? Bool ?? true
        hideMenuIcon = d.object(forKey: "hideMenuIcon") as? Bool ?? false
        language = Lang(rawValue: d.string(forKey: "language") ?? "") ?? .en
        placeholderRules = d.string(forKey: "placeholderRules") ?? "namespace = default, kube-system"
        appearance = Appearance(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        accent = Accent(rawValue: d.string(forKey: "accent") ?? "") ?? .blue
    }

    func resetHotkey() {
        hotkeyCode = kVK_Space
        hotkeyMods = controlKey | optionKey
        hotkeyLabel = "⌃⌥Space"
    }
}
