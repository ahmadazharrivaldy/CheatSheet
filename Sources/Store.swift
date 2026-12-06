import SwiftUI

// MARK: - Store

final class Store: ObservableObject {
    @Published var notes: [Note] = [] {
        didSet {
            rebuildDerived()
            if !suppress { scheduleSave() }
        }
    }
    @Published private(set) var categories: [CatInfo] = []
    @Published private(set) var version = 0
    @Published var isLoading = false

    private(set) var index: [(id: UUID, hay: String)] = []
    private var suppress = false
    private var lastSaved: [Note] = []
    private var saveWork: DispatchWorkItem?
    private let io = DispatchQueue(label: "cheatsheet.io", qos: .utility)

    static var localDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CheatSheet", isDirectory: true)
    }

    static var dataFile: URL { localDir.appendingPathComponent("cheatsheet.json") }

    init() {
        load()
    }

    // MARK: derived data (categories and search index)

    private func rebuildDerived() {
        var counts: [String: Int] = [:]
        var idx: [(id: UUID, hay: String)] = []
        idx.reserveCapacity(notes.count)
        for n in notes {
            for c in n.categories where !c.isEmpty { counts[c, default: 0] += 1 }
            idx.append((id: n.id, hay: n.searchText))
        }
        index = idx
        categories = counts.map { CatInfo(name: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
        version += 1
    }

    private func setNotes(_ n: [Note]) {
        suppress = true
        notes = n
        suppress = false
    }

    // MARK: encode / decode

    static func encode(_ notes: [Note]) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(notes)
    }

    static func decode(_ data: Data) -> [Note]? {
        try? JSONDecoder().decode([Note].self, from: data)
    }

    // MARK: load (async, does not block the UI)

    private func load() {
        isLoading = true
        io.async { [weak self] in
            var notes: [Note]?
            var fresh = false     // true: write to disk now
            if let data = try? Data(contentsOf: Store.dataFile) {
                notes = Store.decode(data)
                if notes == nil {
                    // Corrupt file: keep a copy so it is not overwritten
                    let bad = Store.localDir.appendingPathComponent("cheatsheet-corrupt-\(Int(Date().timeIntervalSince1970)).json")
                    try? FileManager.default.copyItem(at: Store.dataFile, to: bad)
                }
            }
            if notes == nil {
                switch LegacyImport.load() {
                case .notes(let n): notes = n; fresh = true
                case .none: notes = Store.seed; fresh = true
                case .unreadable:
                    // Don't write before an edit, so the migration is retried on the next launch
                    notes = Store.seed
                }
            }
            let result = notes ?? []
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoading = false
                self.setNotes(result)
                self.lastSaved = fresh ? [] : result
                if fresh { self.save() }
            }
        }
    }

    // MARK: save (debounced, in the background)

    private func scheduleSave() {
        guard !isLoading else { return }
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            self?.saveWork = nil
            self?.save()
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
    }

    func save() {
        guard !isLoading else { return }
        let snapshot = notes
        if snapshot == lastSaved && FileManager.default.fileExists(atPath: Store.dataFile.path) { return }
        io.async { [weak self] in
            do {
                try FileManager.default.createDirectory(at: Store.localDir, withIntermediateDirectories: true)
                try Store.encode(snapshot).write(to: Store.dataFile, options: .atomic)
                DispatchQueue.main.async { self?.lastSaved = snapshot }
            } catch {
                NSLog("CheatSheet save error: \(error)")
            }
        }
    }

    /// Called when the app quits: makes sure the last change has been written
    func flush() {
        if saveWork != nil {
            saveWork?.cancel()
            saveWork = nil
            save()
        }
        io.sync { }
    }

    func markUsed(_ id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].uses += 1
        notes[i].lastUsed = Date()
    }

    // MARK: export / import

    func export(to url: URL) throws {
        try Store.encode(notes).write(to: url, options: .atomic)
    }

    /// Merge: entries with the same ID are replaced by the file's version, the rest are added on top.
    func importNotes(_ incoming: [Note], replace: Bool) {
        if replace {
            notes = incoming
            return
        }
        var merged = notes
        var added: [Note] = []
        for n in incoming {
            if let i = merged.firstIndex(where: { $0.id == n.id }) {
                merged[i] = n
            } else {
                added.append(n)
            }
        }
        notes = added + merged
    }

    // MARK: sample data

    static func n(_ cat: String, _ title: String, _ cmd: String, _ detail: String = "", lang: String = "bash") -> Note {
        Note(title: title, categories: cat.isEmpty ? [] : [cat], detail: detail,
             commands: [Command(code: cmd, lang: lang)])
    }

    static let deployYAML = """
    apiVersion: apps/v1
    kind: Deployment
    metadata:
      name: web
      labels:
        app: web
    spec:
      replicas: 2
      selector:
        matchLabels:
          app: web
      template:
        metadata:
          labels:
            app: web
        spec:
          containers:
            - name: nginx
              image: nginx:1.25
              ports:
                - containerPort: 80
    """

    static let seed: [Note] = [
        n("files", "Find files by name", "find . -type f -name \"*.log\"", "Add -mtime -1 for files changed in the last day"),
        n("files", "Largest folders by size", "du -sh * | sort -rh | head -20"),
        n("files", "Search text across files", "grep -rniI \"pattern\" .", "-r recursive, -n line numbers, -i ignore case, -I skip binary"),
        n("files", "Sync a folder over SSH", "rsync -avzP src/ user@host:/dest/", "The trailing slash on src matters"),
        Note(title: "tar.gz", categories: ["files"], detail: "Example of one cheatsheet with several commands",
             commands: [Command(label: "Extract", code: "tar -xzvf {{file:file.tar.gz}} -C {{dir:/target/dir}}"),
                        Command(label: "Create", code: "tar -czvf {{out:out.tar.gz}} {{folder}}/"),
                        Command(label: "List contents", code: "tar -tzvf {{file:file.tar.gz}}")]),
        n("disk", "Disk usage per filesystem", "df -hT"),
        n("disk", "List block devices", "lsblk -f"),
        n("disk", "Check disk I/O", "iostat -xz 1", "Watch %util and await"),
        n("process", "Top processes by memory", "ps aux --sort=-%mem | head -15"),
        n("process", "Top processes by CPU", "ps aux --sort=-%cpu | head -15"),
        n("process", "What is using a port", "ss -tulpn | grep :8080", "Alternative: lsof -i :8080"),
        n("process", "Kill all processes by name", "pkill -f process-name"),
        n("network", "Check TCP connection to host:port", "nc -zv host 443"),
        n("network", "Test HTTP with status code and timing", "curl -sS -o /dev/null -w '%{http_code} %{time_total}s\\n' https://example.com"),
        n("network", "Through a proxy", "curl -x http://proxy:3128 -I https://example.com"),
        n("network", "Check DNS", "dig +short example.com", "Add @dns-server to pick a resolver"),
        n("network", "Show route to a destination", "traceroute -n host"),
        n("systemd", "Service status", "systemctl status name.service"),
        n("systemd", "Live service logs", "journalctl -u name.service -f --since \"10 min ago\""),
        n("systemd", "Failed services", "systemctl --failed"),
        n("ssh", "Local port forward", "ssh -L 8080:localhost:80 user@host"),
        n("ssh", "Copy key to a server", "ssh-copy-id user@host"),
        n("kubernetes", "Pods not Running in all namespaces", "kubectl get pods -A | grep -v Running"),
        n("kubernetes", "Latest events sorted by time", "kubectl get events -A --sort-by=.lastTimestamp | tail -30"),
        n("kubernetes", "Example Deployment YAML", deployYAML, "Example cheatsheet with YAML highlighting", lang: "yaml"),
        n("python", "HTTP request with requests", "import requests\n\nr = requests.get(\"https://example.com\", timeout=5)\nprint(r.status_code)  # check status", lang: "python")
    ]
}
