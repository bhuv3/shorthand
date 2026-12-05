import SwiftUI

struct EditorView: View {
    @ObservedObject var store: SnippetStore
    @State private var selection: Snippet.ID?
    @State private var search = ""

    private var filtered: [Snippet] {
        guard !search.isEmpty else { return store.snippets }
        return store.snippets.filter {
            $0.trigger.localizedCaseInsensitiveContains(search) || $0.replacement.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(filtered, selection: $selection) { snippet in
                VStack(alignment: .leading, spacing: 2) {
                    Text(snippet.trigger.isEmpty ? "(no trigger)" : snippet.trigger)
                        .font(.system(.body, design: .monospaced))
                    Text(snippet.replacement.replacingOccurrences(of: "\n", with: " "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.vertical, 2)
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            .toolbar {
                ToolbarItem {
                    Button(action: add) { Label("New Snippet", systemImage: "plus") }
                        .help("New snippet")
                }
            }
        } detail: {
            if let id = selection, let index = store.snippets.firstIndex(where: { $0.id == id }) {
                SnippetDetail(snippet: $store.snippets[index],
                              isDuplicate: store.isDuplicate(store.snippets[index]),
                              onDelete: { delete(id) })
                    .id(id)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "text.badge.plus").font(.system(size: 34)).foregroundStyle(.secondary)
                    Text("Pick a snippet or press +").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 680, minHeight: 420)
        .onAppear { if selection == nil { selection = store.snippets.first?.id } }
    }

    private func add() {
        let snippet = Snippet(trigger: ":new", replacement: "")
        store.snippets.append(snippet)
        search = ""
        selection = snippet.id
    }

    private func delete(_ id: Snippet.ID) {
        let index = store.snippets.firstIndex { $0.id == id }
        selection = nil
        DispatchQueue.main.async {
            store.snippets.removeAll { $0.id == id }
            if let index, !store.snippets.isEmpty {
                selection = store.snippets[min(index, store.snippets.count - 1)].id
            }
        }
    }
}

private struct SnippetDetail: View {
    @Binding var snippet: Snippet
    let isDuplicate: Bool
    let onDelete: () -> Void

    private var warning: String? {
        if snippet.trigger.count < 2 { return "Triggers need at least 2 characters." }
        if snippet.trigger.contains(" ") { return "Spaces in a trigger reset matching, so it will never fire." }
        if isDuplicate { return "Another snippet uses this trigger." }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Type this").font(.caption).foregroundStyle(.secondary)
                TextField(":trigger", text: $snippet.trigger)
                    .font(.system(.title3, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("To get this").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $snippet.replacement)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.25)))
                    .frame(minHeight: 150)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Placeholders").font(.caption.weight(.semibold))
                Group {
                    Text("{date}  today, like 2026-11-29     {time}  like 14:05")
                    Text("{clipboard}  what you last copied     {cursor}  where the cursor ends up")
                }
                .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Delete Snippet", role: .destructive, action: onDelete)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
