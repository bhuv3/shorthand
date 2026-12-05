import Foundation

enum SelfTest {
    static func run() -> Bool {
        var failures = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "  ok   \(name)" : "  FAIL \(name)")
            if !ok { failures += 1 }
        }

        let date = Snippet(trigger: ":date", replacement: "{date}")
        let addr = Snippet(trigger: "addr", replacement: "short")
        let addrLong = Snippet(trigger: ";addr", replacement: "long")
        let one = Snippet(trigger: "x", replacement: "too short")

        func typed(_ keys: [Matcher.Input]) -> Snippet? {
            var m = Matcher()
            m.setSnippets([date, addr, addrLong, one])
            var hit: Snippet?
            for k in keys { if let s = m.feed(k) { hit = s } }
            return hit
        }
        func chars(_ s: String) -> [Matcher.Input] { s.map { .text(String($0)) } }

        print("Matching")
        check("fires on the trigger's last key", typed(chars("hello :date")) == date)
        check("doesn't fire on a partial trigger", typed(chars(":dat")) == nil)
        check("backspace fixes a typo", typed(chars(":dx") + [.backspace] + chars("ate")) == date)
        check("reset (click / arrow) breaks the trigger", typed(chars(":da") + [.reset] + chars("te")) == nil)
        check("longest trigger wins", typed(chars("my ;addr")) == addrLong)
        check("one-character triggers are ignored", typed(chars("x")) == nil)

        print("Expansion")
        let now = ISO8601DateFormatter().date(from: "2026-11-29T14:05:00Z")!
        let tz = TimeZone.current.secondsFromGMT(for: now)
        let local = now.addingTimeInterval(TimeInterval(-tz))  // so "14:05" prints in any time zone
        check("{date} and {time}", Snippet(trigger: "t", replacement: "{date} {time}").expand(now: local).text == "2026-11-29 14:05")
        check("{clipboard}", Snippet(trigger: "t", replacement: "[{clipboard}]").expand(clipboard: { "hi" }).text == "[hi]")
        let cur = Snippet(trigger: "t", replacement: "Hi {cursor},\nBye").expand()
        check("{cursor} removed from text", cur.text == "Hi ,\nBye")
        check("{cursor} moves back over the rest", cur.cursorBack == 5)
        check("no {cursor} means no move", Snippet(trigger: "t", replacement: "plain").expand().cursorBack == 0)

        print(failures == 0 ? "All passed" : "\(failures) failed")
        return failures == 0
    }
}
