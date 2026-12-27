import SwiftUI
import AppKit

// MARK: - Syntax highlighter

enum Tok: UInt8 {
    case plain = 0, comment, string, keyword, number, builtin, variable, key, flag
}

struct LangDef {
    var primary: [(String, Tok)]      // scanned left to right: comments and strings
    var secondary: [(String, Tok)]    // only colors characters that are not yet colored
    var ci = false
}

final class CompiledLang {
    let primary: NSRegularExpression?
    let primaryKinds: [Tok]
    let secondary: [(NSRegularExpression, Tok)]

    init(_ d: LangDef) {
        var opts: NSRegularExpression.Options = [.anchorsMatchLines]
        if d.ci { opts.insert(.caseInsensitive) }
        if d.primary.isEmpty {
            primary = nil
        } else {
            let joined = d.primary.map { "(\($0.0))" }.joined(separator: "|")
            primary = try? NSRegularExpression(pattern: joined, options: opts)
        }
        primaryKinds = d.primary.map { $0.1 }
        secondary = d.secondary.compactMap { p in
            guard let re = try? NSRegularExpression(pattern: p.0, options: opts) else { return nil }
            return (re, p.1)
        }
    }
}

enum Highlighter {
    static let languages = ["bash", "yaml", "python", "json", "sql", "javascript", "dockerfile", "toml", "text"]

    static func canonical(_ l: String) -> String {
        switch l.lowercased() {
        case "sh", "shell", "zsh", "bash": return "bash"
        case "yml", "yaml": return "yaml"
        case "py", "python": return "python"
        case "js", "ts", "javascript", "typescript": return "javascript"
        case "ini", "toml": return "toml"
        case "json": return "json"
        case "sql": return "sql"
        case "dockerfile": return "dockerfile"
        default: return "text"
        }
    }

    // Note: \x22 is a double quote, \x27 is a single quote.
    static let defs: [String: LangDef] = [
        "bash": LangDef(
            primary: [
                (##"(?:^|(?<=\s))#[^\n]*"##, .comment),
                (##"\x22(?:\\.|[^\x22\\])*\x22"##, .string),
                (##"\x27[^\x27]*\x27"##, .string)
            ],
            secondary: [
                (##"\$\{[^}\n]*\}|\$[A-Za-z_][A-Za-z0-9_]*|\$[0-9@#?*!]"##, .variable),
                (##"(?<=\s)--?[A-Za-z][A-Za-z0-9_-]*"##, .flag),
                (##"\b(?:if|then|else|elif|fi|for|while|until|do|done|case|esac|in|function|select|return|exit|break|continue|local|export|readonly|declare|unset|source|alias|set|shift|trap|eval|exec)\b"##, .keyword),
                (##"\b(?:sudo|ls|cd|cp|mv|rm|mkdir|rmdir|cat|grep|egrep|sed|awk|find|xargs|tar|gzip|gunzip|zip|unzip|curl|wget|ssh-copy-id|ssh|scp|rsync|chmod|chown|chgrp|ps|kill|pkill|top|df|du|free|systemctl|journalctl|docker|podman|kubectl|oc|helm|git|make|echo|printf|read|test|tee|sort|uniq|head|tail|wc|cut|tr|touch|ln|mount|umount|ip|ss|nc|dig|ping|traceroute|apt-get|apt|yum|dnf|rpm|pip|npm|ansible-playbook|ansible|terraform|openssl|nslookup|lsblk|iostat|vmstat|nmap|tcpdump|lsof|crontab|adduser|useradd|usermod|passwd|su|whoami|hostname|uname|date|env|which|man|vi|vim|nano|id)\b"##, .builtin),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ]),
        "yaml": LangDef(
            primary: [
                (##"(?:^|(?<=\s))#[^\n]*"##, .comment),
                (##"\x22(?:\\.|[^\x22\\\n])*\x22"##, .string),
                (##"\x27[^\x27\n]*\x27"##, .string)
            ],
            secondary: [
                (##"^(?:---|\.\.\.)\s*$"##, .keyword),
                (##"(?<=^|[\s-])[A-Za-z0-9_./-]+(?=\s*:(?:\s|$))"##, .key),
                (##"\{\{[^}\n]*\}\}|\$\{[^}\n]*\}|[&*][A-Za-z0-9_-]+"##, .variable),
                (##"\b(?:true|false|null|yes|no|True|False|Null)\b"##, .keyword),
                (##"(?<![\w.])-?\d+(?:\.\d+)?(?![\w.])"##, .number)
            ]),
        "python": LangDef(
            primary: [
                (##"\x22\x22\x22[\s\S]*?\x22\x22\x22"##, .string),
                (##"\x27\x27\x27[\s\S]*?\x27\x27\x27"##, .string),
                (##"#[^\n]*"##, .comment),
                (##"[fFrRbB]{0,2}\x22(?:\\.|[^\x22\\\n])*\x22"##, .string),
                (##"[fFrRbB]{0,2}\x27(?:\\.|[^\x27\\\n])*\x27"##, .string)
            ],
            secondary: [
                (##"(?<=\bdef\s)[A-Za-z_]\w*|(?<=\bclass\s)[A-Za-z_]\w*"##, .key),
                (##"(?<![\w.])@[A-Za-z_][\w.]*"##, .variable),
                (##"\b(?:def|class|return|if|elif|else|for|while|in|not|and|or|is|import|from|as|with|try|except|finally|raise|pass|break|continue|lambda|yield|global|nonlocal|assert|del|async|await|None|True|False|self)\b"##, .keyword),
                (##"\b(?:print|len|range|open|str|int|float|list|dict|set|tuple|bool|type|isinstance|enumerate|zip|map|filter|sorted|sum|min|max|abs|any|all|super|input|sys|os|json|re|subprocess|requests)\b"##, .builtin),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ]),
        "json": LangDef(
            primary: [
                (##"\x22(?:\\.|[^\x22\\\n])*\x22(?=\s*:)"##, .key),
                (##"\x22(?:\\.|[^\x22\\\n])*\x22"##, .string)
            ],
            secondary: [
                (##"\b(?:true|false|null)\b"##, .keyword),
                (##"-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b"##, .number)
            ]),
        "sql": LangDef(
            primary: [
                (##"--[^\n]*"##, .comment),
                (##"/\*[\s\S]*?\*/"##, .comment),
                (##"\x27(?:\x27\x27|[^\x27])*\x27"##, .string)
            ],
            secondary: [
                (##"\b(?:select|from|where|and|or|not|insert|into|values|update|set|delete|create|table|alter|drop|index|join|left|right|inner|outer|on|group|by|order|having|limit|offset|as|distinct|union|all|null|is|in|like|between|case|when|then|else|end|primary|key|foreign|references|default|with|exists)\b"##, .keyword),
                (##"\b(?:count|sum|avg|min|max|now|coalesce|lower|upper|length|concat)(?=\s*\()"##, .builtin),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ],
            ci: true),
        "javascript": LangDef(
            primary: [
                (##"//[^\n]*"##, .comment),
                (##"/\*[\s\S]*?\*/"##, .comment),
                (##"`(?:\\.|[^`\\])*`"##, .string),
                (##"\x22(?:\\.|[^\x22\\\n])*\x22"##, .string),
                (##"\x27(?:\\.|[^\x27\\\n])*\x27"##, .string)
            ],
            secondary: [
                (##"\b(?:const|let|var|function|return|if|else|for|while|do|switch|case|break|continue|new|class|extends|import|export|from|default|async|await|try|catch|finally|throw|typeof|instanceof|in|of|this|null|undefined|true|false|interface|type|enum)\b"##, .keyword),
                (##"\b(?:console|document|window|process|require|module|JSON|Math|Promise|Array|Object|String|Number|Map|Set|fetch)\b"##, .builtin),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ]),
        "dockerfile": LangDef(
            primary: [
                (##"^\s*#[^\n]*"##, .comment),
                (##"\x22(?:\\.|[^\x22\\\n])*\x22"##, .string),
                (##"\x27[^\x27\n]*\x27"##, .string)
            ],
            secondary: [
                (##"^\s*(?:FROM|RUN|CMD|LABEL|EXPOSE|ENV|ADD|COPY|ENTRYPOINT|VOLUME|USER|WORKDIR|ARG|ONBUILD|STOPSIGNAL|HEALTHCHECK|SHELL|MAINTAINER)\b"##, .keyword),
                (##"\bAS\b"##, .keyword),
                (##"\$\{?[A-Za-z_]\w*\}?"##, .variable),
                (##"(?<=\s)--[A-Za-z][\w-]*"##, .flag),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ],
            ci: true),
        "toml": LangDef(
            primary: [
                (##"^\s*[#;][^\n]*|(?<=\s)#[^\n]*"##, .comment),
                (##"\x22(?:\\.|[^\x22\\\n])*\x22"##, .string),
                (##"\x27[^\x27\n]*\x27"##, .string)
            ],
            secondary: [
                (##"^\s*\[[^\]\n]+\]"##, .keyword),
                (##"^\s*[A-Za-z0-9_.-]+(?=\s*=)"##, .key),
                (##"\b(?:true|false)\b"##, .keyword),
                (##"\b\d+(?:\.\d+)?\b"##, .number)
            ])
    ]

    static let compiled: [String: CompiledLang] = defs.mapValues { CompiledLang($0) }
    private static var cache: [String: AttributedString] = [:]   // only used from the main thread

    static func color(_ t: Tok) -> Color? {
        switch t {
        case .plain: return nil
        case .comment: return .adaptive(light: 0x6A737D, dark: .systemGray)
        case .string: return .adaptive(light: 0x1A7F37, dark: .systemGreen)
        case .keyword: return .adaptive(light: 0xBF1D67, dark: .systemPink)
        case .number: return .adaptive(light: 0x953800, dark: .systemOrange)
        case .builtin: return .adaptive(light: 0x0F6E7C, dark: .systemTeal)
        case .variable: return .adaptive(light: 0x8250DF, dark: .systemPurple)
        case .key: return .adaptive(light: 0x0550AE, dark: .systemBlue)
        case .flag: return .adaptive(light: 0x8A5A00, dark: .systemYellow)
        }
    }

    static func highlight(_ code: String, lang: String) -> AttributedString {
        let l = canonical(lang)
        let k = l + "\u{1}" + code
        if let c = cache[k] { return c }
        let out = build(code, lang: l)
        if cache.count > 400 { cache.removeAll() }
        cache[k] = out
        return out
    }

    private static func build(_ code: String, lang: String) -> AttributedString {
        let ns = code as NSString
        let n = ns.length
        guard n > 0, n < 20000, let comp = compiled[lang] else { return AttributedString(code) }

        var kinds = [UInt8](repeating: 0, count: n)
        let full = NSRange(location: 0, length: n)

        if let p = comp.primary {
            p.enumerateMatches(in: code, options: [], range: full) { m, _, _ in
                guard let m = m else { return }
                for i in 0..<comp.primaryKinds.count {
                    let r = m.range(at: i + 1)
                    if r.location != NSNotFound {
                        for j in r.location..<(r.location + r.length) { kinds[j] = comp.primaryKinds[i].rawValue }
                        break
                    }
                }
            }
        }
        for (re, kind) in comp.secondary {
            re.enumerateMatches(in: code, options: [], range: full) { m, _, _ in
                guard let r = m?.range, r.length > 0 else { return }
                for j in r.location..<(r.location + r.length) where kinds[j] == 0 {
                    kinds[j] = kind.rawValue
                }
            }
        }

        var out = AttributedString()
        var start = 0
        while start < n {
            var end = start + 1
            while end < n && kinds[end] == kinds[start] { end += 1 }
            var seg = AttributedString(ns.substring(with: NSRange(location: start, length: end - start)))
            if let c = color(Tok(rawValue: kinds[start]) ?? .plain) { seg.foregroundColor = c }
            out.append(seg)
            start = end
        }
        return out
    }
}
