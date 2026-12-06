import SwiftUI
import AppKit

// MARK: - Code components

/// Truncates the text DISPLAYED in the list so rendering stays light.
/// The stored and copied text is always complete.
enum Preview {
    static let maxLines = 40
    static let maxChars = 3000

    static func clamp(_ code: String) -> String {
        guard !code.isEmpty else { return code }
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        if lines.count > maxLines {
            var head = lines.prefix(maxLines).joined(separator: "\n")
            if head.count > maxChars { head = String(head.prefix(maxChars)) }
            let msg = t("preview_more_lines").replacingOccurrences(of: "%d", with: "\(lines.count - maxLines)")
            return head + "\n… (\(msg))"
        }
        if code.count > maxChars {
            return String(code.prefix(maxChars)) + "\n… (\(t("preview_truncated")))"
        }
        return code
    }
}

enum Mark {
    static let hit = Color(nsColor: .findHighlightColor)

    /// Highlights search words (case-insensitive)
    static func search(_ s: inout AttributedString, _ words: [String]) {
        for w in words where !w.isEmpty {
            var start = s.startIndex
            while start < s.endIndex, let r = s[start...].range(of: w, options: .caseInsensitive) {
                s[r].backgroundColor = hit
                s[r].foregroundColor = .black
                start = r.upperBound
            }
        }
    }

    static func placeholders(_ s: inout AttributedString, code: String) {
        for lit in Placeholders.literals(code) {
            var start = s.startIndex
            while start < s.endIndex, let r = s[start...].range(of: lit) {
                s[r].foregroundColor = .accentColor
                s[r].backgroundColor = Color.accentColor.opacity(0.15)
                start = r.upperBound
            }
        }
    }

    static func text(_ plain: String, _ words: [String]) -> AttributedString {
        var a = AttributedString(plain)
        search(&a, words)
        return a
    }
}

extension Color {
    /// Code block background that adapts to light/dark mode
    static var codeBG: Color { Color(nsColor: .textBackgroundColor).opacity(0.6) }
}

extension View {
    func codeBox() -> some View {
        padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.codeBG))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.18)))
    }
}

struct LangBadge: View {
    let lang: String
    var body: some View {
        Text(Highlighter.canonical(lang))
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(Color.secondary.opacity(0.18)))
            .foregroundStyle(.secondary)
    }
}

struct CodeText: View {
    let code: String
    let lang: String
    var maxLines: Int? = nil
    var marks: [String] = []

    var body: some View {
        var a = Highlighter.highlight(code, lang: lang)
        Mark.placeholders(&a, code: code)
        Mark.search(&a, marks)
        return Text(a)
            .font(.system(size: 12, design: .monospaced))
            .lineLimit(maxLines)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Code block with a language badge in the top-right corner
/// When the code is truncated, a "View all" button appears (only when maxLines is nil).
struct CodeBlock: View {
    let code: String
    let lang: String
    var maxLines: Int? = nil
    var marks: [String] = []

    @State private var expanded = false

    var body: some View {
        let clamped = Preview.clamp(code)
        let truncated = maxLines == nil && clamped != code
        VStack(alignment: .leading, spacing: 4) {
            CodeText(code: expanded ? code : clamped, lang: lang, maxLines: maxLines, marks: marks)
                .padding(.trailing, 44)
                .codeBox()
                .overlay(alignment: .topTrailing) { LangBadge(lang: lang).padding(6) }
            if truncated {
                Button {
                    expanded.toggle()
                } label: {
                    Label(expanded ? t("view_less")
                                   : t("view_all", code.split(separator: "\n", omittingEmptySubsequences: false).count),
                          systemImage: expanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.accentColor)
            }
        }
    }
}

/// Monospace text editor without smart quotes, smart dashes, or autocorrection
