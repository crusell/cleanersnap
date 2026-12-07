import AppKit
import SnapCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let accessItem = NSMenuItem(title: "Accessibility access needed…", action: #selector(showGuide), keyEquivalent: "")
    private let statusSeparator = NSMenuItem.separator()
    private let access = Access()
    private let pausedItem = NSMenuItem(title: "", action: #selector(showGuide), keyEquivalent: "")
    private let draggingItem = NSMenuItem(title: "Snap by Dragging", action: #selector(toggleDragging), keyEquivalent: "")
    private let mover = WindowMover()
    private lazy var tap = EventTap(mover: mover)
    private let settings = Settings.shared
    private let guideStatus = GuideStatus()
    private lazy var updater = Updater()
    private var isDraggingReady = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.lefthalf.inset.filled", accessibilityDescription: "CleanerSnap")
        statusItem.menu = makeMenu()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appQuit),
                                                          name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        access.onChange = { [weak self] in self?.accessChanged() }
        settings.onChange = { [weak self] in self?.settingsChanged() }
        accessChanged()
        access.check()
        // The menu bar and the shortcuts come first.
        DispatchQueue.main.async {
            self.startDragging()
            _ = self.updater
            if Bench.opensSettings { self.showSettings() }
            if !self.settings.guideSeen, !Bench.isRunning { self.showGuide() }
        }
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
        let isOn = settings.snapsByDragging
        tap.set(paused: !isOn || tiling.pausesDragging, leavesOptionToSystem: tiling.usesOption)
        var tapFailed = false
        if trusted { tapFailed = !tap.start() } else { tap.stop() }
        guideStatus.update(trusted: trusted, tapFailed: tapFailed, tilingIsOn: tiling.pausesDragging)
        let isPaused = trusted && isOn && (tapFailed || tiling.pausesDragging)
        draggingItem.state = isOn ? .on : .off
        pausedItem.title = "Drag snapping is paused: \(tapFailed ? "relaunch needed" : "macOS tiling is on")…"
        pausedItem.isHidden = !isPaused
        statusSeparator.isHidden = trusted && !isPaused
        statusItem.button?.appearsDisabled = !trusted || isPaused
    }

    @objc private func endDrag() { tap.reset() }

    private func accessChanged() {
        let trusted = access.trusted
        statusItem.button?.appearsDisabled = !trusted
        accessItem.isHidden = trusted
        statusSeparator.isHidden = trusted
        registerShortcuts()
        updateDragging()
    }

    private func settingsChanged() {
        for item in statusItem.menu?.items ?? [] { showShortcut(in: item) }
        registerShortcuts()
        updateDragging()
    }

    private func registerShortcuts() {
        // Without access the keys do nothing here, so they are left to other apps.
        HotKeys.shared.set(access.trusted ? SnapAction.allCases.compactMap { action in
            settings.shortcuts[action].map { ($0, { [weak self] in self?.perform(action) }) }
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

    /// The user may have changed the tiling settings. Quitting deactivates too.
    @objc private func appDeactivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app?.bundleIdentifier == "com.apple.systempreferences" { updateDragging() }
    }

    // MARK: Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        for item in [accessItem, pausedItem, draggingItem] { item.target = self }
        pausedItem.isHidden = true
        menu.addItem(accessItem)
        menu.addItem(pausedItem)
        menu.addItem(statusSeparator)
        for group in SnapAction.groups {
            menu.addItem(.sectionHeader(title: group.title))
            for action in group.actions { menu.addItem(item(for: action)) }
        }
        menu.addItem(.separator())
        menu.addItem(draggingItem)
        for (title, action, key) in [("Settings…", #selector(showSettings), ","), ("Welcome Guide…", #selector(showGuide), ""),
                                     ("Check for Updates…", #selector(checkForUpdates), ""), ("About CleanerSnap", #selector(showAbout), "")] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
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
        showShortcut(in: item)
        return item
    }

    private func showShortcut(in item: NSMenuItem) {
        guard let action = item.representedObject as? SnapAction else { return }
        let shortcut = settings.shortcuts[action]
        item.keyEquivalent = shortcut?.menuKey ?? ""
        item.keyEquivalentModifierMask = shortcut?.menuModifiers ?? []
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

    @objc private func toggleDragging() {
        settings.snapsByDragging.toggle()
    }

    @objc private func showGuide() {
        OnboardingWindow.shared.show(guideStatus) { [weak self] in self?.updateDragging() }
    }

    @objc private func showSettings() {
        OnboardingWindow.shared.stopFloating()
        SettingsWindow.shared.show(updater: updater)
    }

    @objc private func checkForUpdates() {
        OnboardingWindow.shared.stopFloating()
        updater.check()
    }

    @objc private func showAbout() {
        OnboardingWindow.shared.stopFloating()
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel()
    }
}
