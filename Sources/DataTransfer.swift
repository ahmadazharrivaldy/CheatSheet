import AppKit
import UniformTypeIdentifiers

// MARK: - File export / import

enum DataTransfer {
    static func filename() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return "cheatsheet-\(f.string(from: Date())).json"
    }

    /// Returns a status message, or nil if cancelled
    static func exportFile(_ store: Store) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        p.nameFieldStringValue = filename()
        p.canCreateDirectories = true
        guard p.runModal() == .OK, let url = p.url else { return nil }
        do {
            try store.export(to: url)
            return t("export_ok").replacingOccurrences(of: "%d", with: "\(store.notes.count)")
        } catch {
            return t("export_fail") + error.localizedDescription
        }
    }

    static func importFile(_ store: Store) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        p.canChooseDirectories = false
        guard p.runModal() == .OK, let url = p.url else { return nil }
        guard let data = try? Data(contentsOf: url), let incoming = Store.decode(data) else {
            return t("import_fail")
        }
        let a = NSAlert()
        a.messageText = t("import_q").replacingOccurrences(of: "%d", with: "\(incoming.count)")
        a.informativeText = t("import_q_desc")
        a.addButton(withTitle: t("merge"))
        a.addButton(withTitle: t("replace"))
        a.addButton(withTitle: t("cancel"))
        switch a.runModal() {
        case .alertFirstButtonReturn: store.importNotes(incoming, replace: false)
        case .alertSecondButtonReturn: store.importNotes(incoming, replace: true)
        default: return nil
        }
        return t("import_ok").replacingOccurrences(of: "%d", with: "\(incoming.count)")
    }
}
