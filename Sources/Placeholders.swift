import Foundation

// MARK: - Placeholder {{name}} / {{name:default}} / {{name:a|b|c}}

struct Placeholder: Identifiable {
    let name: String
    let options: [String]          // suggestions from the command; the first is the default
    var def: String? { options.first }
    var id: String { name }
}

enum Placeholders {
    // Names without spaces only, so Helm/Jinja templates like {{ .Values.x }} are not detected
    static let re = try! NSRegularExpression(pattern: #"\{\{([A-Za-z_][A-Za-z0-9_-]*)(?::([^{}\n]*))?\}\}"#)

    private static func matches(_ code: String) -> [NSTextCheckingResult] {
        guard code.contains("{{") else { return [] }
        return re.matches(in: code, range: NSRange(location: 0, length: (code as NSString).length))
    }

    static func splitOptions(_ raw: String) -> [String] {
        raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Unique per name, in order of appearance. Suggestions from repeated occurrences are merged.
    static func parse(_ code: String) -> [Placeholder] {
        let ns = code as NSString
        var order: [String] = []
        var opts: [String: [String]] = [:]
        for m in matches(code) {
            let name = ns.substring(with: m.range(at: 1))
            if opts[name] == nil { order.append(name); opts[name] = [] }
            let d = m.range(at: 2)
            if d.location != NSNotFound {
                for o in splitOptions(ns.substring(with: d)) where !opts[name]!.contains(o) {
                    opts[name]!.append(o)
                }
            }
        }
        return order.map { Placeholder(name: $0, options: opts[$0] ?? []) }
    }

    /// Literal text of each placeholder, for coloring
    static func literals(_ code: String) -> [String] {
        let ns = code as NSString
        return Array(Set(matches(code).map { ns.substring(with: $0.range) }))
    }

    /// An empty value falls back to the command's first suggestion (the default)
    static func fill(_ code: String, values: [String: String]) -> String {
        var defaults: [String: String] = [:]
        for p in parse(code) { defaults[p.name] = p.def ?? "" }
        let ns = NSMutableString(string: code)
        for m in matches(code).reversed() {
            let name = ns.substring(with: m.range(at: 1))
            let v = values[name] ?? ""
            ns.replaceCharacters(in: m.range, with: v.isEmpty ? (defaults[name] ?? "") : v)
        }
        return ns as String
    }
}

/// Global suggestions (from Settings) and recently used values
enum PlaceholderMemory {
    static let recentKey = "placeholderRecent"
    static let maxRecent = 3

    /// One rule per line: "namespace = default, prod, dev". Lines starting with # are ignored.
    static func global() -> [String: [String]] {
        var out: [String: [String]] = [:]
        for line in Settings.shared.placeholderRules.split(separator: "\n") {
            let l = line.trimmingCharacters(in: .whitespaces)
            guard !l.hasPrefix("#"), let eq = l.firstIndex(of: "=") else { continue }
            let name = l[..<eq].trimmingCharacters(in: .whitespaces)
            let vals = l[l.index(after: eq)...].split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !name.isEmpty && !vals.isEmpty { out[name, default: []] += vals }
        }
        return out
    }

    static func recent() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: recentKey) as? [String: [String]] ?? [:]
    }

    static func remember(_ values: [String: String]) {
        var r = recent()
        for (name, v) in values {
            let v = v.trimmingCharacters(in: .whitespaces)
            guard !v.isEmpty else { continue }
            var list = r[name] ?? []
            list.removeAll { $0 == v }
            list.insert(v, at: 0)
            r[name] = Array(list.prefix(maxRecent))
        }
        UserDefaults.standard.set(r, forKey: recentKey)
    }

    static func clearRecent() { UserDefaults.standard.removeObject(forKey: recentKey) }
}
