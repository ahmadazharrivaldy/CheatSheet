import SwiftUI

/// Text waiting for its placeholders to be filled in before copying
struct FillRequest: Equatable {
    let noteID: UUID
    let title: String
    let code: String
    let lang: String
    var hints: [String: String] = [:]
}

/// One suggestion in the fill form
struct Suggestion: Hashable {
    let value: String
    let recent: Bool
}

/// Placeholder form shown before copying
struct FillView: View {
    let req: FillRequest
    var onCopy: (String) -> Void
    var onCancel: () -> Void

    @State private var values: [String: String] = [:]
    @State private var showPreview = true
    @FocusState private var focus: String?

    private let global = PlaceholderMemory.global()
    private let recent = PlaceholderMemory.recent()

    var fields: [Placeholder] { Placeholders.parse(req.code) }
    var result: String { Placeholders.fill(req.code, values: values) }

    /// Suggestions from the command, then global ones, then recent values (no duplicates)
    func suggestions(_ f: Placeholder) -> [Suggestion] {
        var seen = Set<String>()
        var out: [Suggestion] = []
        for v in f.options + (global[f.name] ?? []) where seen.insert(v).inserted {
            out.append(Suggestion(value: v, recent: false))
        }
        for v in recent[f.name] ?? [] where seen.insert(v).inserted {
            out.append(Suggestion(value: v, recent: true))
        }
        return out
    }

    func matches(_ s: Suggestion, typed: String) -> Bool {
        typed.isEmpty || s.value.localizedCaseInsensitiveContains(typed)
    }

    func binding(_ name: String) -> Binding<String> {
        Binding(get: { values[name] ?? "" }, set: { values[name] = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                if geo.size.width >= 700 {
                    HStack(alignment: .top, spacing: 0) {
                        ScrollView { form.padding(16) }
                            .frame(width: max(320, geo.size.width * 0.45))
                        Divider()
                        ScrollView { previewPane.padding(16) }
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            form
                            Button(showPreview ? t("hide_preview") : t("show_preview")) {
                                showPreview.toggle()
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            if showPreview { CodeBlock(code: result, lang: req.lang) }
                        }
                        .padding(16)
                    }
                }
            }
            Divider()
            HStack {
                Text(t("fill_hint")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button(t("cancel"), action: onCancel).keyboardShortcut(.cancelAction)
                Button(t("copy_raw")) { onCopy(req.code) }
                Button(t("copy_btn")) { copy() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
        .background {
            // ⌥1–9: pick the Nth suggestion for the active field
            Group {
                ForEach(1...9, id: \.self) { i in
                    Button("") { pick(index: i - 1) }
                        .keyboardShortcut(KeyEquivalent(Character("\(i)")), modifiers: .option)
                }
            }
            .frame(width: 0, height: 0)
            .opacity(0)
        }
        .onAppear { focus = fields.first?.name }
    }

    var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(t("fill_title")).font(.headline)
            Text(req.title).font(.system(size: 12)).foregroundStyle(.secondary)
            ForEach(fields) { f in field(f) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var previewPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t("ed_preview")).font(.caption).foregroundStyle(.secondary)
            CodeBlock(code: result, lang: req.lang)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func field(_ f: Placeholder) -> some View {
        let sugg = suggestions(f)
        let typed = values[f.name] ?? ""
        let active = focus == f.name
        return VStack(alignment: .leading, spacing: 5) {
            Text(f.name).font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(active ? Color.accentColor : .secondary)
            if let h = req.hints[f.name], !h.isEmpty {
                Text(h)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField(f.def ?? f.name, text: binding(f.name))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13, design: .monospaced))
                .focused($focus, equals: f.name)
                .onSubmit { next(after: f) }
                .onKeyPress(keys: [.tab]) { press in
                    // ⇥ completes with the first matching suggestion; if there is none, moves to the next field as usual
                    guard !press.modifiers.contains(.shift), !typed.isEmpty,
                          let m = sugg.first(where: { matches($0, typed: typed) }), m.value != typed
                    else { return .ignored }
                    values[f.name] = m.value
                    return .handled
                }
            if !sugg.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(Array(sugg.enumerated()), id: \.element) { i, s in
                        chip(s, number: active && i < 9 ? i + 1 : nil,
                             selected: typed == s.value,
                             dim: !matches(s, typed: typed)) {
                            values[f.name] = s.value
                            focus = f.name
                        }
                    }
                }
            }
        }
    }

    func chip(_ s: Suggestion, number: Int?, selected: Bool, dim: Bool,
              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let n = number {
                    Text("⌥\(n)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                }
                if s.recent {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                Text(s.value).font(.system(size: 11, design: .monospaced))
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(selected ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.16)))
            .overlay(Capsule().stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1))
            .opacity(dim ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .help(s.recent ? t("recent") : "")
    }

    func pick(index: Int) {
        guard let name = focus, let f = fields.first(where: { $0.name == name }) else { return }
        let sugg = suggestions(f)
        guard sugg.indices.contains(index) else { return }
        values[name] = sugg[index].value
    }

    func copy() {
        PlaceholderMemory.remember(values)
        onCopy(result)
    }

    /// Enter moves to the next field; on the last field it copies
    func next(after f: Placeholder) {
        let fs = fields
        if let i = fs.firstIndex(where: { $0.name == f.name }), i + 1 < fs.count {
            focus = fs[i + 1].name
        } else {
            copy()
        }
    }
}
