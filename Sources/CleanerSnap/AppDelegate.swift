import AppKit
import SnapCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let accessItem = NSMenuItem(title: "Accessibility access needed…", action: #selector(requestAccess), keyEquivalent: "")
    private let accessSeparator = NSMenuItem.separator()
    private let access = Access()
    private let mover = WindowMover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.lefthalf.inset.filled", accessibilityDescription: "CleanerSnap")
        statusItem.menu = makeMenu()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appQuit),
                                                          name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        access.onChange = { [weak self] in self?.accessChanged() }
        accessChanged()
        access.check()
        Bench.launched(trusted: access.trusted)
    }

    private func accessChanged() {
        let trusted = access.trusted
        statusItem.button?.appearsDisabled = !trusted
        accessItem.isHidden = trusted
        accessSeparator.isHidden = trusted
        // Without access the keys do nothing here, so they are left to other apps.
        HotKeys.shared.set(trusted ? SnapAction.allCases.map { action in
            (action.defaultShortcut, { [weak self] in self?.perform(action) })
        } : [])
    }

    private func perform(_ action: SnapAction) {
        // The menu does not activate CleanerSnap, so the app in front is still the one the user was in.
        // Its own windows are left alone: asking itself through Accessibility would run AppKit off the main thread.
        guard access.check(), let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid() else {
            return NSSound.beep()
        }
        mover.perform(action, pid: pid, displays: Displays.current()) { outcome in
            if outcome == .cannotMove { DispatchQueue.main.async { NSSound.beep() } }
        }
    }

    @objc private func appQuit(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        mover.forget(pid: app.processIdentifier)
    }

    // MARK: Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        accessItem.target = self
        menu.addItem(accessItem)
        menu.addItem(accessSeparator)
        for group in SnapAction.groups {
            menu.addItem(.sectionHeader(title: group.title))
            for action in group.actions { menu.addItem(item(for: action)) }
        }
        menu.addItem(.separator())
        // Without an action these are greyed out; their features come in later phases.
        for title in ["Snap by Dragging", "Settings…", "Welcome Guide…", "Check for Updates…", "About CleanerSnap"] {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        }
        menu.addItem(withTitle: "Quit CleanerSnap", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    private func item(for action: SnapAction) -> NSMenuItem {
        let item = NSMenuItem(title: action.title, action: #selector(performItem), keyEquivalent: "")
        item.target = self
        item.representedObject = action
        // Show the key that is registered, not a translated or mirrored one.
        item.allowsAutomaticKeyEquivalentLocalization = false
        let shortcut = action.defaultShortcut
        item.keyEquivalent = shortcut.menuKey
        item.keyEquivalentModifierMask = shortcut.menuModifiers
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        access.check()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(performItem) || access.trusted
    }

    @objc private func performItem(_ item: NSMenuItem) {
        if let action = item.representedObject as? SnapAction { perform(action) }
    }

    @objc private func requestAccess() {
        Access.request()
    }
}

private extension Shortcut {
    var menuKey: String {
        let arrows = ["←": NSLeftArrowFunctionKey, "→": NSRightArrowFunctionKey, "↑": NSUpArrowFunctionKey, "↓": NSDownArrowFunctionKey]
        return arrows[key].flatMap(UnicodeScalar.init).map { String($0) } ?? key.lowercased()
    }

    var menuModifiers: NSEvent.ModifierFlags {
        [(Self.control, NSEvent.ModifierFlags.control), (Self.option, .option), (Self.shift, .shift), (Self.command, .command)]
            .reduce(into: []) { if modifiers & $1.0 != 0 { $0.insert($1.1) } }
    }
}
