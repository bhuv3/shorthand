# Shorthand

A menu bar text expander for macOS, in the spirit of espanso and TextExpander. Type `:sig` anywhere and it turns into your signature.

- Works in every app: browsers, Slack, Teams, VS Code, Terminal, Notes.
- Placeholders: `{date}`, `{time}`, `{clipboard}`, and `{cursor}` to choose where the cursor lands.
- Short text is typed; long or multi-line text is pasted, and your clipboard is put back afterwards.
- Edit snippets in the app (menu bar icon → Edit Snippets…, ⌘,) or in the JSON file.
- Pauses itself while you're in its own window, so editing `:date` doesn't expand it.
- Doesn't see password fields (macOS hides keystrokes there from every app).

## Build & install

```bash
./build.sh install
```

Builds `build/Shorthand.app`, copies it to `~/Applications` and opens it. Needs macOS 13+ and the Xcode command line tools.

It needs two permissions in System Settings → Privacy & Security:

1. **Input Monitoring**: to notice when you've typed a trigger.
2. **Accessibility**: to delete the trigger and type the replacement.

Turn on **Shorthand** in both, then choose **Relaunch** from its menu.

> The app is ad-hoc signed, so macOS forgets both permissions after each rebuild. Remove Shorthand from both lists and add it again. With a signing identity, run `SIGN_ID="…" ./build.sh install` and they stick.

## Snippets file

`~/Library/Application Support/Shorthand/snippets.json`

```json
[
  { "trigger": ":sig", "replacement": "Thanks,\nYour Name" }
]
```

After editing it by hand, choose **Reload Snippets File** from the menu. The `id` field is optional; the app adds one when it saves.

## Test the logic

```bash
.build/release/Shorthand --selftest
```

## Files

| File | What it does |
|---|---|
| `KeyWatcher.swift` | Listen-only event tap that turns key presses into characters |
| `Matcher.swift` | Remembers recent typing and spots a completed trigger (pure logic, tested) |
| `Typist.swift` | Posts backspaces, then types or pastes the replacement |
| `Snippet.swift` | Snippet model, placeholders, JSON storage |
| `EditorView.swift` | SwiftUI snippet editor |
| `AppDelegate.swift` | Menu bar icon, menu, permissions, editor window |
