import AppKit
import Carbon

/// Deletes the trigger and inserts the expansion by posting keyboard events (needs Accessibility).
/// Short single-line text is typed directly; long or multi-line text goes through the clipboard,
/// which is restored afterwards.
enum Typist {
    static var hasPostPermission: Bool { CGPreflightPostEventAccess() }
    static func requestPostPermission() { _ = CGRequestPostEventAccess() }

    private static let source = CGEventSource(stateID: .privateState)

    static func replace(triggerLength: Int, with expansion: Expansion) {
        tap(UInt16(kVK_Delete), times: triggerLength)

        let text = expansion.text
        if text.count > 80 || text.contains("\n") || text.contains("\t") {
            paste(text) {
                tap(UInt16(kVK_LeftArrow), times: expansion.cursorBack)
            }
        } else {
            type(text)
            tap(UInt16(kVK_LeftArrow), times: expansion.cursorBack)
        }
    }

    // MARK: - Posting events

    private static func post(_ code: UInt16, down: Bool, flags: CGEventFlags = []) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        event.flags = flags  // ignore modifiers you may still be holding
        event.setIntegerValueField(.eventSourceUserData, value: KeyWatcher.ownEventMarker)
        event.post(tap: .cghidEventTap)
    }

    private static func tap(_ code: UInt16, times: Int, flags: CGEventFlags = []) {
        for _ in 0..<max(0, times) {
            post(code, down: true, flags: flags)
            post(code, down: false, flags: flags)
            usleep(1500)
        }
    }

    /// Types text as Unicode keystrokes, a few characters per event.
    private static func type(_ text: String) {
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            var end = min(i + 16, units.count)
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }  // don't split emoji
            var chunk = Array(units[i..<end])
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                event.setIntegerValueField(.eventSourceUserData, value: KeyWatcher.ownEventMarker)
                event.post(tap: .cghidEventTap)
            }
            usleep(2000)
            i = end
        }
    }

    /// Puts text on the clipboard, presses ⌘V, then puts your old clipboard back.
    private static func paste(_ text: String, then done: @escaping () -> Void) {
        let pb = NSPasteboard.general
        let saved: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { item in
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { if let data = item.data(forType: type) { copy[type] = data } }
            return copy
        }

        pb.clearContents()
        pb.setString(text, forType: .string)
        let ours = pb.changeCount

        tap(UInt16(kVK_ANSI_V), times: 1, flags: .maskCommand)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            done()
            guard pb.changeCount == ours else { return }  // something else copied meanwhile: leave it
            pb.clearContents()
            let items = saved.map { entry -> NSPasteboardItem in
                let item = NSPasteboardItem()
                for (type, data) in entry { item.setData(data, forType: type) }
                return item
            }
            if !items.isEmpty { pb.writeObjects(items) }
        }
    }
}
