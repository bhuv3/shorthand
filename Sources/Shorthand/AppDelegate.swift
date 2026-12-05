import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let store = SnippetStore()
    private let watcher = KeyWatcher()
    private var editorWindow: NSWindow?
    private var permissionTimer: Timer?

    private var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "enabled")
            watcher.setEnabled(newValue)
            updateIcon()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        watcher.setSnippets(store.snippets)
        watcher.setEnabled(enabled)
        store.onChange = { [weak self] in self?.watcher.setSnippets($0) }
        watcher.onMatch = { snippet in
            Typist.replace(triggerLength: snippet.trigger.count, with: snippet.expand())
        }

        if !Typist.hasPostPermission { Typist.requestPostPermission() }
        if KeyWatcher.hasListenPermission {
            watcher.start()
        } else {
            KeyWatcher.requestListenPermission()
        }

        // Keep trying to start the watcher in case permission arrives while we're running.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, !self.watcher.isRunning, KeyWatcher.hasListenPermission else { return }
            self.watcher.start()
            self.updateIcon()
        }

        if !permissionsOK { openEditor() }
    }

    private var permissionsOK: Bool { KeyWatcher.hasListenPermission && Typist.hasPostPermission && watcher.isRunning }

    private func updateIcon() {
        let symbol = !permissionsOK ? "exclamationmark.triangle" : (enabled ? "text.badge.plus" : "text.badge.xmark")
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Shorthand")
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        updateIcon()

        let toggle = item(enabled ? "Expansion On" : "Expansion Off", #selector(toggleEnabled))
        toggle.state = enabled ? .on : .off
        menu.addItem(toggle)
        menu.addItem(item("Edit Snippets…", #selector(openEditor), key: ","))

        if !KeyWatcher.hasListenPermission || !watcher.isRunning {
            menu.addItem(.separator())
            menu.addItem(disabled("Needs Input Monitoring"))
            menu.addItem(item("Open Input Monitoring Settings…", #selector(openListenSettings)))
        }
        if !Typist.hasPostPermission {
            menu.addItem(.separator())
            menu.addItem(disabled("Needs Accessibility"))
            menu.addItem(item("Open Accessibility Settings…", #selector(openAccessibilitySettings)))
        }
        if !permissionsOK {
            menu.addItem(item("Relaunch", #selector(relaunch)))
        }

        menu.addItem(.separator())
        menu.addItem(item("Show Snippets File", #selector(revealFile)))
        menu.addItem(item("Reload Snippets File", #selector(reloadFile)))
        let login = item("Launch at Login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(item("Quit Shorthand", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: - Actions

    @objc private func toggleEnabled() { enabled.toggle() }

    @objc private func openEditor() {
        if editorWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: EditorView(store: store)))
            window.title = "Shorthand"
            window.setContentSize(NSSize(width: 760, height: 480))
            window.isReleasedWhenClosed = false
            window.center()
            editorWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        editorWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func revealFile() { NSWorkspace.shared.activateFileViewerSelecting([SnippetStore.fileURL]) }
    @objc private func reloadFile() { store.reloadFromDisk() }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Shorthand: launch at login failed: \(error)")
        }
    }

    @objc private func openListenSettings() {
        KeyWatcher.requestListenPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func openAccessibilitySettings() {
        Typist.requestPostPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Menu bar apps have no main menu, so ⌘C/⌘V/⌘Z wouldn't work in the editor without this.
    private func installEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}
