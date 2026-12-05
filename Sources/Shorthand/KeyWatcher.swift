import AppKit
import CoreGraphics

/// Listen-only global event tap (needs Input Monitoring). Feeds typed characters to the Matcher
/// and asks the Typist to expand when a trigger completes.
final class KeyWatcher {
    /// Stamped on events Shorthand posts itself, so they are not fed back into the matcher.
    static let ownEventMarker: Int64 = 0x5348_4F52  // 'SHOR'

    var onMatch: ((Snippet) -> Void)?

    private var tap: CFMachPort?
    private var matcher = Matcher()
    private let lock = NSLock()
    private var paused = false        // Shorthand itself is frontmost (you're editing snippets)
    private var enabled = true

    static var hasListenPermission: Bool { CGPreflightListenEventAccess() }
    static func requestListenPermission() { _ = CGRequestListenEventAccess() }

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.setPaused(app?.processIdentifier == getpid())
        }
    }

    func setSnippets(_ snippets: [Snippet]) {
        lock.lock(); matcher.setSnippets(snippets); lock.unlock()
    }

    func setEnabled(_ on: Bool) {
        lock.lock(); enabled = on; _ = matcher.feed(.reset); lock.unlock()
    }

    private func setPaused(_ p: Bool) {
        lock.lock(); paused = p; _ = matcher.feed(.reset); lock.unlock()
    }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: tapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        self.tap = tap

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "Shorthand event tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    // Keys that move the cursor or leave the current word: forget what was typed.
    private static let resetKeys: Set<Int64> = [
        36, 76,               // return, keypad enter
        48, 53,               // tab, escape
        117,                  // forward delete
        115, 119, 116, 121,   // home, end, page up, page down
        123, 124, 125, 126,   // arrows
    ]

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEventMarker { return }

        let input: Matcher.Input
        if type == .keyDown {
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) || Self.resetKeys.contains(code) {
                input = .reset
            } else if code == 51 {
                input = .backspace
            } else {
                var length = 0
                var chars = [UniChar](repeating: 0, count: 8)
                event.keyboardGetUnicodeString(maxStringLength: chars.count, actualStringLength: &length, unicodeString: &chars)
                input = .text(String(utf16CodeUnits: chars, count: length))
            }
        } else {
            input = .reset  // mouse click: the cursor probably moved
        }

        lock.lock()
        let active = enabled && !paused
        let match = active ? matcher.feed(input) : nil
        lock.unlock()

        if let match {
            // Let the trigger's last key reach the app before we start deleting.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.onMatch?(match) }
        }
    }
}

private let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
    if let refcon {
        Unmanaged<KeyWatcher>.fromOpaque(refcon).takeUnretainedValue().handle(type, event)
    }
    return Unmanaged.passUnretained(event)
}
