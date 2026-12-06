import SwiftUI
import AppKit

// MARK: - Views

/// Search query: "#label" tokens filter by category, the rest is searched in the text
struct SearchQuery {
    var tags: [String] = []      // lowercase, without "#"
    var words: [String] = []     // lowercase
    var rawWords: [String] = []  // original case, for the new cheatsheet title

    init(_ q: String) {
        for tok in q.split(separator: " ").map(String.init) {
            if tok.hasPrefix("#") {
                let tag = String(tok.dropFirst()).lowercased()
                if !tag.isEmpty { tags.append(tag) }
            } else {
                words.append(tok.lowercased())
                rawWords.append(tok)
            }
        }
    }
}

struct ContentView: View {
    @ObservedObject var store: Store
    @ObservedObject var state: AppState
    @ObservedObject var settings = Settings.shared
    var onClose: () -> Void

    @State private var query = ""
    @State private var selected = 0
    @State private var results: [Note] = []
    @State private var totalMatches = 0
    @State private var editing: Note?
    @State private var isNew = false
    @State private var filling: FillRequest?
    @State private var activeCmd = 0      // active command in the selected cheatsheet
    @State private var pendingDelete: Note?
    @State private var hovered: UUID?
    @State private var toast: String?
    @State private var showSettings = false
    @State private var selectedCategory: String?
    @State private var visibleCategories = 10
    @FocusState private var searchFocused: Bool

    static let maxShown = 300
    static let wideWidth: CGFloat = 700

    var parsed: SearchQuery { SearchQuery(query) }
    var selectedNote: Note? { results.indices.contains(selected) ? results[selected] : nil }

    var body: some View {
        ZStack {
            if let note = editing {
                EditorView(note: note, isNew: isNew,
                           onSave: { saved in
                               if isNew {
                                   var n = saved
                                   n.lastUsed = Date()   // a new cheatsheet appears on top
                                   store.notes.insert(n, at: 0)
                               } else if let i = store.notes.firstIndex(where: { $0.id == saved.id }) {
                                   store.notes[i] = saved
                               }
                               editing = nil
                               searchFocused = true
                           },
                           onCancel: { editing = nil; searchFocused = true })
            } else if let req = filling {
                FillView(req: req,
                         onCopy: { text in
                             filling = nil
                             finishCopy(text, id: req.noteID)
                             searchFocused = true
                         },
                         onCancel: { filling = nil; searchFocused = true })
            } else if showSettings {
                SettingsView(store: store, settings: settings,
                             onBack: { showSettings = false; searchFocused = true })
            } else {
                mainView
            }
        }
        .frame(minWidth: 560, minHeight: 420)
        .background(.regularMaterial)
        .onChange(of: state.focusTick) { _, _ in
            query = ""
            selected = 0
            editing = nil
            filling = nil
            pendingDelete = nil
            showSettings = state.wantSettings
            state.wantSettings = false
            searchFocused = true
            recompute(keepSelection: false)
        }
        .onChange(of: query) { _, _ in selected = 0; pendingDelete = nil; recompute(keepSelection: false) }
        .onChange(of: selectedCategory) { _, _ in selected = 0; recompute(keepSelection: false) }
        .onChange(of: store.version) { _, _ in recompute() }
        .onChange(of: showSettings) { _, _ in updateBusy() }
        .onChange(of: editing) { _, _ in updateBusy() }
        .onChange(of: filling) { _, _ in updateBusy() }
        .onChange(of: selected) { _, _ in activeCmd = 0 }
        .onAppear { searchFocused = true; recompute() }
    }

    func updateBusy() { state.busy = showSettings || editing != nil || filling != nil }

    // MARK: search and ordering

    func recompute(keepSelection: Bool = true) {
        let prev = keepSelection ? selectedNote?.id : nil
        let q = parsed
        let notes = store.notes
        let idx = store.index
        let useIndex = idx.count == notes.count

        var hits: [(note: Note, order: Int, titleHit: Bool)] = []
        for i in 0..<notes.count {
            let n = notes[i]
            if let c = selectedCategory, !n.categories.contains(c) { continue }
            if !q.tags.isEmpty {
                let cats = n.categories.map { $0.lowercased() }
                if !q.tags.allSatisfy({ tag in cats.contains { $0.hasPrefix(tag) } }) { continue }
            }
            var titleHit = false
            if !q.words.isEmpty {
                let h = useIndex ? idx[i].hay : n.searchText
                if !q.words.allSatisfy({ h.contains($0) }) { continue }
                let tl = n.title.lowercased()
                titleHit = q.words.allSatisfy { tl.contains($0) }
            }
            hits.append((n, i, titleHit))
        }
        // Title matches first, then most recently used, then original order
        hits.sort { a, b in
            if a.titleHit != b.titleHit { return a.titleHit }
            let da = a.note.lastUsed ?? .distantPast, db = b.note.lastUsed ?? .distantPast
            if da != db { return da > db }
            return a.order < b.order
        }
        results = hits.prefix(Self.maxShown).map { $0.note }
        totalMatches = hits.count
        if let p = prev, let i = results.firstIndex(where: { $0.id == p }) {
            selected = i
        } else if selected >= results.count {
            selected = max(0, results.count - 1)
        }
    }

    // MARK: main layout

    var mainView: some View {
        VStack(spacing: 0) {
            searchBar
            categoryBar
            Divider()
            GeometryReader { geo in
                if geo.size.width >= Self.wideWidth {
                    HStack(spacing: 0) {
                        list(wide: true)
                            .frame(width: max(270, geo.size.width * 0.4))
                        Divider()
                        detailPane
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    list(wide: false)
                }
            }
            Divider()
            footer
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let d = pendingDelete { deleteBar(d) }
                if let msg = toast {
                    Text(msg)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(.white)
                        .transition(.opacity)
                }
            }
            .padding(.bottom, 40)
        }
    }

    var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(t("search"), text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 18))
                .focused($searchFocused)
                .onSubmit {
                    if let d = pendingDelete { delete(d) } else if let n = selectedNote { copyNote(n) }
                }
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onKeyPress(keys: [.tab]) { press in
                    guard let n = selectedNote, n.commands.count > 1 else { return .ignored }
                    let d = press.modifiers.contains(.shift) ? -1 : 1
                    activeCmd = (activeCmd + d + n.commands.count) % n.commands.count
                    return .handled
                }
                .onKeyPress(.escape) {
                    if pendingDelete != nil { pendingDelete = nil }
                    else if !query.isEmpty { query = "" }
                    else { onClose() }
                    return .handled
                }
            Button { state.pinned.toggle() } label: {
                Image(systemName: state.pinned ? "pin.fill" : "pin")
                    .foregroundStyle(state.pinned ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(state.pinned ? t("pin_on") : t("pin_off"))
            Button { newNote() } label: { Image(systemName: "plus") }
                .buttonStyle(.plain)
                .keyboardShortcut("n", modifiers: .command)
                .disabled(store.isLoading)
                .help(t("add_help"))
            Button { showSettings = true } label: { Image(systemName: "gearshape") }
                .buttonStyle(.plain)
                .keyboardShortcut(",", modifiers: .command)
                .help(t("settings"))
        }
        .padding(14)
        .background {
            // Shortcuts without a visible button
            Group {
                Button("") { if let n = selectedNote { edit(n) } }
                    .keyboardShortcut("e", modifiers: .command)
                Button("") { if let n = selectedNote { pendingDelete = n } }
                    .keyboardShortcut(.delete, modifiers: .command)
                ForEach(1...9, id: \.self) { i in
                    Button("") { if let n = selectedNote, n.commands.count >= i { copyNote(n, index: i - 1) } }
                        .keyboardShortcut(KeyEquivalent(Character("\(i)")), modifiers: .command)
                }
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .disabled(selectedNote == nil)
        }
    }

    var footer: some View {
        HStack {
            Text("↑↓ \(t("select"))    \((selectedNote?.commands.count ?? 0) > 1 ? "⇥ \(t("switch_cmd"))    " : "")⏎ \(t("copy"))    ⌘E \(t("edit_short"))    ⌘N \(t("add"))")
                .lineLimit(1)
            Spacer()
            if totalMatches > results.count {
                Text("\(t("showing")) \(results.count)/\(totalMatches)")
            } else {
                Text("\(totalMatches) \(t("notes_count"))")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .help(t("hotkey_tip", settings.hotkeyLabel))
    }

    func deleteBar(_ d: Note) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "trash").foregroundStyle(.red)
            Text(t("delete_q", d.title)).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Spacer()
            Button(t("cancel")) { pendingDelete = nil }
            Button(t("delete"), role: .destructive) { delete(d) }
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .controlSize(.small)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.25)))
        .shadow(radius: 8, y: 2)
        .padding(.horizontal, 14)
        .frame(maxWidth: 520)
    }

    // MARK: list

    func list(wide: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { idx, note in
                        row(note, isSelected: idx == selected, wide: wide)
                            .id(note.id)
                            .onTapGesture(count: 2) { selected = idx; copyNote(note) }
                            .simultaneousGesture(TapGesture().onEnded { selected = idx; pendingDelete = nil })
                            .contextMenu {
                                Button(t("copy_btn")) { copyNote(note) }
                                Button(t("edit")) { edit(note) }
                                Divider()
                                Button(t("delete"), role: .destructive) { pendingDelete = note }
                            }
                    }
                    if store.isLoading {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(t("loading")).foregroundStyle(.secondary)
                        }
                        .padding(30)
                    } else if results.isEmpty {
                        emptyState
                    }
                }
                .padding(8)
            }
            .onChange(of: selected) { _, new in
                if results.indices.contains(new) { proxy.scrollTo(results[new].id) }
            }
        }
    }

    var emptyState: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        return VStack(spacing: 10) {
            Image(systemName: q.isEmpty ? "tray" : "magnifyingglass")
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
            Text(q.isEmpty ? (store.notes.isEmpty ? t("empty_title") : t("no_results")) : t("no_results_for", q))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                newNote(prefill: q.isEmpty ? nil : parsed)
            } label: {
                Label(q.isEmpty || parsed.rawWords.isEmpty
                      ? t("ed_new_cheat")
                      : t("create_from", parsed.rawWords.joined(separator: " ")),
                      systemImage: "plus")
            }
            .controlSize(.small)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }

    func row(_ note: Note, isSelected: Bool, wide: Bool) -> some View {
        let words = parsed.words
        let showActions = hovered == note.id || isSelected
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(Mark.text(note.title, words))
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if showActions {
                    iconButton("doc.on.doc", t("copy_btn")) { copyNote(note) }
                    iconButton("pencil", t("edit")) { edit(note) }
                } else {
                    if note.commands.count > 1 {
                        Text(t("cmd_n", note.commands.count))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    if !wide { categoryChips(note.categories, limit: 2) }
                }
            }
            if !wide && isSelected {
                detailBody(note, compact: true).padding(.top, 4)
            } else {
                Text(Mark.text(firstLine(note.commands.first?.code ?? ""), words))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.22)
                      : hovered == note.id ? Color.secondary.opacity(0.08) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered = note.id } else if hovered == note.id { hovered = nil }
        }
    }

    func iconButton(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .frame(width: 20, height: 18)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }

    func firstLine(_ s: String) -> String {
        s.split(separator: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map(String.init) ?? ""
    }

    // MARK: detail

    var detailPane: some View {
        Group {
            if let n = selectedNote {
                ScrollView {
                    detailBody(n, compact: false)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "text.cursor").font(.system(size: 24)).foregroundStyle(.tertiary)
                    Text(t("empty_select")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
        }
    }

    func detailBody(_ note: Note, compact: Bool) -> some View {
        let words = parsed.words
        let fields = Placeholders.parse(note.commands.map { $0.code }.joined(separator: "\n"))
        let multi = note.commands.count > 1
        let isCurrent = note.id == selectedNote?.id
        return VStack(alignment: .leading, spacing: 10) {
            if !compact {
                Text(Mark.text(note.title, words))
                    .font(.system(size: 16, weight: .semibold))
                    .textSelection(.enabled)
                if !note.categories.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(note.categories, id: \.self) { c in
                            Button { selectedCategory = (selectedCategory == c) ? nil : c } label: {
                                Text(c)
                                    .font(.system(size: 11, weight: .medium))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill(selectedCategory == c
                                                               ? Color.accentColor.opacity(0.35)
                                                               : Color.secondary.opacity(0.18)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            ForEach(Array(note.commands.enumerated()), id: \.element.id) { i, cmd in
                commandBlock(note, index: i, cmd: cmd, words: words,
                             active: multi && isCurrent && i == activeCmd, multi: multi)
            }
            if !note.detail.isEmpty {
                Text(Mark.text(note.detail, words))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !fields.isEmpty || note.uses > 0 {
                HStack(spacing: 10) {
                    if !fields.isEmpty {
                        Label("\(t("placeholders")): \(fields.map { $0.name }.joined(separator: ", "))",
                              systemImage: "curlybraces")
                    }
                    if note.uses > 0 {
                        Label(t("used_n", note.uses), systemImage: "clock.arrow.circlepath")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button { copyNote(note) } label: { Text("\(t("copy_btn"))  ⏎") }
                    .buttonStyle(.borderedProminent)
                if multi {
                    Button { copyAll(note) } label: { Text(t("copy_all")) }
                }
                Button { edit(note) } label: { Text("\(t("edit"))  ⌘E") }
                Button(role: .destructive) { pendingDelete = note } label: { Text("\(t("delete"))  ⌘⌫") }
            }
            .controlSize(.small)
        }
    }

    func commandBlock(_ note: Note, index i: Int, cmd: Command, words: [String],
                      active: Bool, multi: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if multi || !cmd.label.isEmpty {
                HStack(spacing: 6) {
                    if multi {
                        Text("⌘\(i + 1)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(active ? Color.accentColor : .secondary)
                    }
                    if !cmd.label.isEmpty {
                        Text(Mark.text(cmd.label, words)).font(.system(size: 12, weight: .medium))
                    }
                    Spacer()
                    iconButton("doc.on.doc", t("copy_btn")) { copyNote(note, index: i) }
                }
            }
            CodeBlock(code: cmd.code, lang: cmd.lang, marks: words)
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(active ? Color.accentColor : Color.clear, lineWidth: 1.5))
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { copyNote(note, index: i) }
        .simultaneousGesture(TapGesture().onEnded { if note.id == selectedNote?.id { activeCmd = i } })
    }

    // MARK: categories

    var categoryBar: some View {
        let cats = store.categories
        return HStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip(t("all"), count: store.notes.count, active: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(cats.prefix(visibleCategories)) { c in
                            chip(c.name, count: c.count, active: selectedCategory == c.name) {
                                selectedCategory = (selectedCategory == c.name) ? nil : c.name
                            }
                            .id(c.name)
                        }
                    }
                    .padding(.leading, 14)
                }
                .onChange(of: visibleCategories) { old, new in
                    if new > old, cats.indices.contains(old) {
                        withAnimation { proxy.scrollTo(cats[old].name, anchor: .leading) }
                    }
                }
            }
            if cats.count > visibleCategories {
                Button("\(t("more")) +\(min(10, cats.count - visibleCategories))") {
                    visibleCategories += 10
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.accentColor)
            } else if cats.count > 10 {
                Button(t("less")) { visibleCategories = 10 }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.bottom, 8)
        .padding(.trailing, 14)
    }

    func chip(_ text: String, count: Int, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(text)
                Text("\(count)").foregroundStyle(.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(active ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.18)))
            .overlay(Capsule().stroke(active ? Color.accentColor : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    func categoryChips(_ cats: [String], limit: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(cats.prefix(limit), id: \.self) { c in
                Text(c)
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.2)))
            }
            if cats.count > limit {
                Text("+\(cats.count - limit)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: actions

    func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        pendingDelete = nil
        selected = max(0, min(results.count - 1, selected + delta))
    }

    func newNote(prefill: SearchQuery? = nil) {
        guard !store.isLoading else { return }
        var n = Note()
        if let p = prefill {
            n.title = p.rawWords.joined(separator: " ")
            n.categories = p.tags.map { tag in
                store.categories.first { $0.name.lowercased().hasPrefix(tag) }?.name ?? tag
            }
        } else if let c = selectedCategory {
            n.categories = [c]
        }
        isNew = true
        editing = n
    }

    func edit(_ note: Note) {
        pendingDelete = nil
        isNew = false
        editing = note
    }

    func delete(_ note: Note) {
        store.notes.removeAll { $0.id == note.id }
        pendingDelete = nil
    }

    /// Copies one command (default: the active one). If it has placeholders, asks for values first.
    func copyNote(_ note: Note, index: Int? = nil) {
        let i = index ?? (note.id == selectedNote?.id ? activeCmd : 0)
        guard note.commands.indices.contains(i) else { return }
        let cmd = note.commands[i]
        copyCode(note, code: cmd.code, lang: cmd.lang)
    }

    func copyAll(_ note: Note) {
        copyCode(note, code: note.allCode, lang: note.commands.first?.lang ?? "bash")
    }

    func copyCode(_ note: Note, code: String, lang: String) {
        pendingDelete = nil
        if Placeholders.parse(code).isEmpty {
            finishCopy(code, id: note.id)
        } else {
            filling = FillRequest(noteID: note.id, title: note.title, code: code, lang: lang, hints: note.hints)
        }
    }

    func finishCopy(_ text: String, id: UUID) {
        guard !text.isEmpty else { return }
        store.markUsed(id)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        if state.pinned {
            withAnimation { toast = t("copied") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation { toast = nil }
            }
        } else {
            onClose()
        }
    }
}
