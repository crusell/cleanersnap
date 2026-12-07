import AppKit
import SnapCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let accessItem = NSMenuItem(title: "Accessibility access needed…", action: #selector(requestAccess), keyEquivalent: "")
    private let statusSeparator = NSMenuItem.separator()
    private let access = Access()
    private let tilingItem = NSMenuItem(title: "Drag snapping is paused: macOS tiling is on…", action: #selector(openTilingSettings), keyEquivalent: "")
    private let draggingItem = NSMenuItem(title: "Snap by Dragging", action: #selector(toggleDragging), keyEquivalent: "")
    private let mover = WindowMover()
    private lazy var tap = EventTap(mover: mover)
    private let draggingKey = "SnapByDragging"
    private var isDraggingReady = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.lefthalf.inset.filled", accessibilityDescription: "CleanerSnap")
        statusItem.menu = makeMenu()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appQuit),
                                                          name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        UserDefaults.standard.register(defaults: [draggingKey: true])
        access.onChange = { [weak self] in self?.accessChanged() }
        accessChanged()
        access.check()
        // The menu bar and the shortcuts come first.
        DispatchQueue.main.async { self.startDragging() }
        Bench.launched(trusted: access.trusted)
    }

    private func startDragging() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(appDeactivated), name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(updateDragging), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(updateDragging), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(endDrag), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(endDrag),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        tap.recheck = { [weak self] in self?.updateDragging() }
        isDraggingReady = true
        updateDragging()
    }

    /// Brings the event tap and everything that shows its state in line with access and the settings.
    @objc private func updateDragging() {
        // While launching, startDragging is still to come.
        guard isDraggingReady else { return }
        let trusted = access.check()
        let tiling = SystemTiling.current()
        let isOn = UserDefaults.standard.bool(forKey: draggingKey)
        tap.set(paused: !isOn || tiling.pausesDragging, leavesOptionToSystem: tiling.usesOption)
        if trusted { tap.start() } else { tap.stop() }
        let isPaused = trusted && isOn && tiling.pausesDragging
        draggingItem.state = isOn ? .on : .off
        tilingItem.isHidden = !isPaused
        statusSeparator.isHidden = trusted && !isPaused
        statusItem.button?.appearsDisabled = !trusted || isPaused
    }

    @objc private func endDrag() { tap.reset() }

    private func accessChanged() {
        let trusted = access.trusted
        statusItem.button?.appearsDisabled = !trusted
        accessItem.isHidden = trusted
        statusSeparator.isHidden = trusted
        // Without access the keys do nothing here, so they are left to other apps.
        HotKeys.shared.set(trusted ? SnapAction.allCases.map { action in
            (action.defaultShortcut, { [weak self] in self?.perform(action) })
        } : [])
        updateDragging()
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

    /// The user may have changed the tiling settings. Quitting deactivates too.
    @objc private func appDeactivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app?.bundleIdentifier == "com.apple.systempreferences" { updateDragging() }
    }

    // MARK: Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        for item in [accessItem, tilingItem, draggingItem] { item.target = self }
        tilingItem.isHidden = true
        menu.addItem(accessItem)
        menu.addItem(tilingItem)
        menu.addItem(statusSeparator)
        for group in SnapAction.groups {
            menu.addItem(.sectionHeader(title: group.title))
            for action in group.actions { menu.addItem(item(for: action)) }
        }
        menu.addItem(.separator())
        menu.addItem(draggingItem)
        // Without an action these are greyed out; their features come in later phases.
        for title in ["Settings…", "Welcome Guide…", "Check for Updates…", "About CleanerSnap"] {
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
        updateDragging()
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

    @objc private func openTilingSettings() {
        SystemSettings.open(.desktopAndDock)
    }

    @objc private func toggleDragging() {
        UserDefaults.standard.set(draggingItem.state != .on, forKey: draggingKey)
        updateDragging()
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
