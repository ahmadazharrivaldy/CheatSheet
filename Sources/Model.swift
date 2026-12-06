import Foundation

// MARK: - Model

/// Only used to read legacy "notes" entries (step-by-step)
private struct LegacyStep: Decodable {
    var text: String?
    var code: String?
    var lang: String?
}

/// One command inside a cheatsheet
struct Command: Identifiable, Codable, Equatable {
    var id = UUID()
    var label: String = ""     // optional, e.g. "Extract" / "Create"
    var code: String = ""
    var lang: String = "bash"

    enum CodingKeys: String, CodingKey { case id, label, code, lang }

    init(id: UUID = UUID(), label: String = "", code: String = "", lang: String = "bash") {
        self.id = id
        self.label = label
        self.code = code
        self.lang = lang
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                  label: try c.decodeIfPresent(String.self, forKey: .label) ?? "",
                  code: try c.decodeIfPresent(String.self, forKey: .code) ?? "",
                  lang: try c.decodeIfPresent(String.self, forKey: .lang) ?? "bash")
    }
}

struct Note: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String = ""
    var categories: [String] = []
    var detail: String = ""
    var commands: [Command] = [Command()]
    var uses: Int = 0            // number of times copied
    var lastUsed: Date? = nil    // last copied / created, used for list ordering
    var hints: [String: String] = [:]   // description per placeholder name

    enum CodingKeys: String, CodingKey {
        case id, title, category, categories, detail, commands, command, lang, steps, uses, lastUsed, hints
    }

    /// All commands joined, for "Copy all"
    var allCode: String {
        commands.map { $0.code }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    var searchText: String {
        var parts = [title, detail] + categories
        for c in commands { parts.append(c.label); parts.append(c.code) }
        return parts.joined(separator: " ").lowercased()
    }

    init(id: UUID = UUID(), title: String = "", categories: [String] = [],
         detail: String = "", commands: [Command] = [Command()],
         uses: Int = 0, lastUsed: Date? = nil, hints: [String: String] = [:]) {
        self.id = id
        self.title = title
        self.categories = categories
        self.detail = detail
        self.commands = commands
        self.uses = uses
        self.lastUsed = lastUsed
        self.hints = hints
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        let title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        // Compatible with old files: a single "category" field becomes a one-element array
        var cats = try c.decodeIfPresent([String].self, forKey: .categories) ?? []
        if cats.isEmpty, let legacy = try c.decodeIfPresent(String.self, forKey: .category), !legacy.isEmpty {
            cats = [legacy]
        }
        let detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        var cmds = (try? c.decodeIfPresent([Command].self, forKey: .commands)) ?? []
        if cmds.isEmpty {
            // Old format: a single "command" + "lang"
            let code = try c.decodeIfPresent(String.self, forKey: .command) ?? ""
            let lang = try c.decodeIfPresent(String.self, forKey: .lang) ?? "bash"
            if !code.isEmpty { cmds = [Command(code: code, lang: lang)] }
        }
        if cmds.isEmpty, let steps = (try? c.decodeIfPresent([LegacyStep].self, forKey: .steps)) ?? nil {
            // Legacy "notes" data: each step becomes one labeled command
            cmds = steps.filter { !($0.code ?? "").isEmpty }
                .map { Command(label: $0.text ?? "", code: $0.code ?? "", lang: $0.lang ?? "bash") }
        }
        if cmds.isEmpty { cmds = [Command()] }
        let uses = (try? c.decodeIfPresent(Int.self, forKey: .uses)) ?? nil
        let lastUsed = (try? c.decodeIfPresent(Date.self, forKey: .lastUsed)) ?? nil
        self.init(id: id, title: title, categories: cats, detail: detail, commands: cmds,
                  uses: uses ?? 0, lastUsed: lastUsed,
                  hints: ((try? c.decodeIfPresent([String: String].self, forKey: .hints)) ?? nil) ?? [:])
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(categories, forKey: .categories)
        try c.encode(detail, forKey: .detail)
        try c.encode(commands, forKey: .commands)
        if uses > 0 { try c.encode(uses, forKey: .uses) }
        try c.encodeIfPresent(lastUsed, forKey: .lastUsed)
        if !hints.isEmpty { try c.encode(hints, forKey: .hints) }
    }
}

struct CatInfo: Identifiable {
    let name: String
    let count: Int
    var id: String { name }
}
