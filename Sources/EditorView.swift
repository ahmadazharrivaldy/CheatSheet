import SwiftUI

struct EditorView: View {
    @State var note: Note
    let isNew: Bool
    var onSave: (Note) -> Void
    var onCancel: () -> Void

    @State private var detailExpanded = false
    @State private var expandedCmds: Set<UUID> = []
    @State private var placeholdersOpen = true

    var valid: Bool {
        !note.title.trimmingCharacters(in: .whitespaces).isEmpty
            && note.commands.contains { !$0.code.isEmpty }
    }

    /// Expand / collapse button
    func expandButton(_ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: on ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 11))
        }
        .buttonStyle(.borderless)
        .help(on ? t("collapse") : t("expand"))
    }

    /// Code editor height: fixed, or sized to the content when expanded
    func editorHeight(_ code: String, expanded: Bool, base: CGFloat) -> CGFloat {
        guard expanded else { return base }
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).count
        return min(max(CGFloat(lines) * 15 + 20, base * 2), 1400)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(isNew ? t("ed_new_cheat") : t("edit")).font(.headline)
                    TextField(t("f_title"), text: $note.title).textFieldStyle(.roundedBorder)
                    CategoryTagField(categories: $note.categories)
                    HStack {
                        Text(t("f_detail")).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        expandButton(detailExpanded) { detailExpanded.toggle() }
                    }
                    TextField(t("f_detail"), text: $note.detail, axis: .vertical)
                        .lineLimit(detailExpanded ? 8...40 : 1...3)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Text(t("f_command")).font(.subheadline.bold())
                        Spacer()
                        Button { note.commands.append(Command(lang: note.commands.last?.lang ?? "bash")) } label: {
                            Label(t("ed_add_cmd"), systemImage: "plus")
                        }
                    }
                    .padding(.top, 4)
                    Text(t("placeholder_hint")).font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach($note.commands) { $cmd in
                        commandEditor($cmd)
                    }
                    placeholderDocs
                }
                .padding(16)
            }
            Divider()
            HStack {
                Spacer()
                Button(t("cancel"), action: onCancel).keyboardShortcut(.cancelAction)
                Button(t("save")) { onSave(cleaned()) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!valid)
            }
            .padding(12)
        }
    }

    /// Placeholder names from all commands, in order of appearance
    var placeholderNames: [String] {
        Placeholders.parse(note.commands.map { $0.code }.joined(separator: "\n")).map { $0.name }
    }

    @ViewBuilder var placeholderDocs: some View {
        let names = placeholderNames
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.easeInOut(duration: 0.15)) { placeholdersOpen.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .rotationEffect(.degrees(placeholdersOpen ? 90 : 0))
                        Text(t("ed_placeholders")).font(.subheadline.bold())
                        Text("\(names.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if placeholdersOpen {
                ForEach(names, id: \.self) { name in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(name)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 140, alignment: .leading)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        TextField(t("ph_desc"), text: Binding(
                            get: { note.hints[name] ?? "" },
                            set: { note.hints[name] = $0 }), axis: .vertical)
                            .lineLimit(1...6)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                }
            }
            .padding(.top, 4)
        }
    }

    /// Drops empty commands and placeholder descriptions that are empty or no longer used
    func cleaned() -> Note {
        var n = note
        n.commands = n.commands.filter { !$0.code.isEmpty }
        let names = Set(placeholderNames)
        n.hints = n.hints.filter { names.contains($0.key) && !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        return n
    }

    func commandEditor(_ cmd: Binding<Command>) -> some View {
        let cid = cmd.wrappedValue.id
        let idx = note.commands.firstIndex(where: { $0.id == cid }) ?? 0
        let multi = note.commands.count > 1
        let expanded = expandedCmds.contains(cid)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if multi {
                    Text("\(idx + 1).").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                }
                TextField(t("f_label"), text: cmd.label).textFieldStyle(.roundedBorder)
                Picker("", selection: cmd.lang) {
                    ForEach(Highlighter.languages, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 110)
                expandButton(expanded) {
                    if expanded { expandedCmds.remove(cid) } else { expandedCmds.insert(cid) }
                }
                if multi {
                    Button { move(idx, -1) } label: { Image(systemName: "arrow.up") }
                        .disabled(idx == 0)
                    Button { move(idx, 1) } label: { Image(systemName: "arrow.down") }
                        .disabled(idx >= note.commands.count - 1)
                    Button(role: .destructive) { note.commands.removeAll { $0.id == cid } } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            CodeEditor(text: cmd.code)
                .frame(height: editorHeight(cmd.wrappedValue.code, expanded: expanded, base: multi ? 90 : 140))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
            if !cmd.wrappedValue.code.isEmpty {
                CodeBlock(code: cmd.wrappedValue.code, lang: cmd.wrappedValue.lang, maxLines: 8)
            }
        }
        .padding(multi ? 10 : 0)
        .background(RoundedRectangle(cornerRadius: 8).fill(multi ? Color.secondary.opacity(0.08) : Color.clear))
    }

    func move(_ i: Int, _ d: Int) {
        let j = i + d
        guard note.commands.indices.contains(i), note.commands.indices.contains(j) else { return }
        note.commands.swapAt(i, j)
    }
}
