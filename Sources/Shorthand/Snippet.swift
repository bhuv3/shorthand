import AppKit

struct Snippet: Codable, Identifiable, Equatable {
    var id = UUID()
    var trigger: String
    var replacement: String

    init(id: UUID = UUID(), trigger: String, replacement: String) {
        self.id = id
        self.trigger = trigger
        self.replacement = replacement
    }

    /// `id` is optional in the JSON file, so hand-written entries can leave it out.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        trigger = try c.decode(String.self, forKey: .trigger)
        replacement = try c.decode(String.self, forKey: .replacement)
    }
}

/// Text ready to insert, plus how far to move the cursor back afterwards (for `{cursor}`).
struct Expansion: Equatable {
    var text: String
    var cursorBack: Int
}

extension Snippet {
    static let defaults: [Snippet] = [
        Snippet(trigger: ":date", replacement: "{date}"),
        Snippet(trigger: ":time", replacement: "{time}"),
        Snippet(trigger: ":now", replacement: "{date} {time}"),
        Snippet(trigger: ":shrug", replacement: "¯\\_(ツ)_/¯"),
        Snippet(trigger: ":mail", replacement: "you@example.com"),
        Snippet(trigger: ":sig", replacement: "Thanks,\nYour Name"),
        Snippet(trigger: ":meet", replacement: "Hi {cursor},\n\nCould we find 15 minutes this week to talk about this?\n\nThanks!"),
        Snippet(trigger: ":paste", replacement: "\"{clipboard}\""),
    ]

    /// Fills in `{date}`, `{time}`, `{clipboard}` and works out where `{cursor}` should land.
    func expand(now: Date = Date(), clipboard: () -> String = { NSPasteboard.general.string(forType: .string) ?? "" }) -> Expansion {
        var text = replacement
        if text.contains("{date}") { text = text.replacingOccurrences(of: "{date}", with: Self.format(now, "yyyy-MM-dd")) }
        if text.contains("{time}") { text = text.replacingOccurrences(of: "{time}", with: Self.format(now, "HH:mm")) }
        if text.contains("{clipboard}") { text = text.replacingOccurrences(of: "{clipboard}", with: clipboard()) }

        guard let range = text.range(of: "{cursor}") else { return Expansion(text: text, cursorBack: 0) }
        let after = text[range.upperBound...]
        text.removeSubrange(range)
        return Expansion(text: text.replacingOccurrences(of: "{cursor}", with: ""), cursorBack: after.replacingOccurrences(of: "{cursor}", with: "").count)
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        return f.string(from: date)
    }
}

/// Snippets saved as JSON in ~/Library/Application Support/Shorthand/snippets.json.
final class SnippetStore: ObservableObject {
    @Published var snippets: [Snippet] {
        didSet {
            guard snippets != oldValue else { return }
            save()
            onChange?(snippets)
        }
    }
    var onChange: (([Snippet]) -> Void)?

    static let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Shorthand", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("snippets.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? JSONDecoder().decode([Snippet].self, from: data) {
            snippets = saved
        } else {
            snippets = Snippet.defaults
            save()
        }
    }

    func reloadFromDisk() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let saved = try? JSONDecoder().decode([Snippet].self, from: data) else { return }
        snippets = saved
    }

    func isDuplicate(_ snippet: Snippet) -> Bool {
        snippets.contains { $0.id != snippet.id && $0.trigger == snippet.trigger }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(snippets) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }
}
