/// Remembers what you just typed and spots when it ends with a trigger.
/// Pure logic with no system calls, so it can be tested on its own (`Shorthand --selftest`).
struct Matcher {
    enum Input {
        case text(String)  // characters a key press produced
        case backspace
        case reset         // cursor moved, mouse clicked, app switched, shortcut pressed...
    }

    private(set) var buffer = ""
    private var triggers: [(String, Snippet)] = []  // longest first, so ";addr" wins over "addr" when both match
    private let maxLength = 128

    mutating func setSnippets(_ snippets: [Snippet]) {
        triggers = snippets
            .filter { $0.trigger.count >= 2 }
            .map { ($0.trigger, $0) }
            .sorted { $0.0.count > $1.0.count }
    }

    /// Returns the snippet to expand, if this input completed a trigger.
    mutating func feed(_ input: Input) -> Snippet? {
        switch input {
        case .reset:
            buffer = ""
            return nil
        case .backspace:
            if !buffer.isEmpty { buffer.removeLast() }
            return nil
        case .text(let s):
            guard !s.isEmpty else { return nil }
            buffer += s
            if buffer.count > maxLength { buffer.removeFirst(buffer.count - maxLength) }
            for (trigger, snippet) in triggers where buffer.hasSuffix(trigger) {
                buffer = ""
                return snippet
            }
            return nil
        }
    }
}
