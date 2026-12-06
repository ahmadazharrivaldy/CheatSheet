import Foundation
import CryptoKit
import Security

// MARK: - Legacy data migration (encrypted version, read-only)

/// An earlier version stored encrypted notes-<timestamp>.cheat files (AES-GCM + LZFSE),
/// sometimes in a cloud folder. This is only used once, to read old data into the local JSON format.
enum LegacyImport {
    static func candidateDirs() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let d = UserDefaults.standard
        var dirs = [Store.localDir]
        if let custom = d.string(forKey: "customFolder"), !custom.isEmpty {
            dirs.append(URL(fileURLWithPath: custom, isDirectory: true))
        }
        dirs.append(home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/CheatSheet"))
        let cloud = home.appendingPathComponent("Library/CloudStorage")
        for name in (try? fm.contentsOfDirectory(atPath: cloud.path)) ?? []
        where name.hasPrefix("GoogleDrive") || name.hasPrefix("OneDrive") {
            let root = cloud.appendingPathComponent(name)
            for sub in ["My Drive/CheatSheet", "Drive Saya/CheatSheet", "CheatSheet"] {
                dirs.append(root.appendingPathComponent(sub))
            }
        }
        return dirs
    }

    static func key() -> SymmetricKey? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "local.cheatsheet.app",
                                kSecAttrAccount as String: "notes-key",
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        var data: Data?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess { data = out as? Data }
        if data == nil { data = try? Data(contentsOf: Store.localDir.appendingPathComponent(".key")) }
        guard let k = data, k.count == 32 else { return nil }
        return SymmetricKey(data: k)
    }

    static func decrypt(_ blob: Data, key: SymmetricKey) -> Data? {
        let v1 = Data("CSHT1".utf8), v2 = Data("CSHT2".utf8)
        let compressed = blob.starts(with: v2)
        guard compressed || blob.starts(with: v1),
              let box = try? AES.GCM.SealedBox(combined: blob.dropFirst(v1.count)),
              let raw = try? AES.GCM.open(box, using: key) else { return nil }
        return compressed ? (try? (raw as NSData).decompressed(using: .lzfse) as Data) : raw
    }

    enum Result { case notes([Note]), unreadable, none }

    /// .unreadable if an old file exists but could not be read (e.g. Keychain access denied)
    static func load() -> Result {
        let fm = FileManager.default
        let plain = Store.localDir.appendingPathComponent("notes.json")
        var files: [URL] = []
        for dir in candidateDirs() {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            files += items.filter { $0.lastPathComponent.hasPrefix("notes-") && $0.pathExtension == "cheat" }
        }
        files.sort { $0.lastPathComponent > $1.lastPathComponent }
        if !files.isEmpty, let k = key() {
            for f in files {
                if let blob = try? Data(contentsOf: f), let json = decrypt(blob, key: k),
                   let n = try? JSONDecoder().decode([Note].self, from: json) { return .notes(n) }
            }
        }
        if let data = try? Data(contentsOf: plain), let n = try? JSONDecoder().decode([Note].self, from: data) {
            return .notes(n)
        }
        return files.isEmpty ? .none : .unreadable
    }
}
