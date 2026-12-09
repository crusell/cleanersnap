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
    private lazy var tiler = Tiler(mover: mover)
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
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        tap.recheck = { [weak self] in self?.updateDragging() }
        tap.dropped = { [weak self] in self?.tiler.dropped(at: $0) }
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
        // The benchmarks must leave the user's windows alone.
        tiler.keptApps = settings.keptApps
        tiler.floatingApps = settings.floatingApps
        tiler.set(trusted && !SystemTiling.isStageManagerOn && !Bench.isRunning ? settings.tiledDisplays : [])
        tap.set(paused: !isOn || tiling.pausesDragging, tiling: tiling, tiled: tiler.displays)
        var tapFailed = false
        if trusted { tapFailed = !tap.start() } else { tap.stop() }
        guideStatus.update(trusted: trusted, tapFailed: tapFailed, tilingIsOn: tiling.pausesDragging || tiling.takesTopEdge)
        let isPaused = trusted && isOn && (tapFailed || tiling.pausesDragging)
        draggingItem.state = isOn ? .on : .off
        pausedItem.title = "Drag snapping is paused: \(tapFailed ? "relaunch needed" : "macOS tiling is on")…"
        pausedItem.isHidden = !isPaused
        statusSeparator.isHidden = trusted && !isPaused
        statusItem.button?.appearsDisabled = !trusted || isPaused
    }

    @objc private func endDrag() { tap.reset() }

    @objc private func displaysChanged() {
        tap.reset()
        updateDragging()
    }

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
            // Left to other apps while no display is tiled.
            if action.needsTiling, settings.tiledDisplays.isEmpty { return nil }
            return settings.shortcuts[action].map { ($0, { [weak self] in self?.perform(action) }) }
        } : [])
    }

    private func perform(_ action: SnapAction) {
        // The menu does not activate CleanerSnap, so the app in front is still the one the user was in.
        // Its own windows are left alone: asking itself through Accessibility would run AppKit off the main thread.
        let app = NSWorkspace.shared.frontmostApplication
        guard access.check(), let pid = app?.processIdentifier, pid != getpid() else { return NSSound.beep() }
        let displays = Displays.current()
        if action.isSwitch {
            return mover.findDisplay(pid: pid, displays: displays) { display in
                DispatchQueue.main.async { self.toggle(action, on: display ?? self.displayAtPointer()) }
            }
        }
        mover.perform(action, pid: pid, displays: displays) { outcome in
            DispatchQueue.main.async {
                if outcome == .cannotMove { NSSound.beep() }
                // New windows of the app follow the last one floated or tiled again.
                if let id = app?.bundleIdentifier, outcome == .floats || outcome == .tilesAgain {
                    if outcome == .floats { self.settings.floatingApps.insert(id) } else { self.settings.floatingApps.remove(id) }
                }
                self.tiler.poke(after: 0)
            }
        }
    }

    private func displayAtPointer() -> Display? {
        Displays.current().holding(Displays.flip(CGRect(origin: NSEvent.mouseLocation, size: .zero)))
    }

    /// For Tile this display and Keep app on this display.
    private func toggle(_ action: SnapAction, on display: Display?) {
        guard let display, !SystemTiling.isStageManagerOn else { return NSSound.beep() }
        let uuid = Tiler.uuid(display.id)
        if action == .tile {
            settings.tiledDisplays.formSymmetricDifference([uuid])
        } else if let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, tiler.isOn {
            let isKept = settings.keptApps[app] == uuid
            settings.keptApps[app] = isKept ? nil : uuid
            // Nothing else would show that it worked.
            if !isKept { tap.flash(display) }
        } else {
            NSSound.beep()
        }
    }

    private func isOn(_ action: SnapAction, on display: Display) -> Bool {
        let uuid = Tiler.uuid(display.id)
        if action == .tile { return settings.tiledDisplays.contains(uuid) }
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier.map { settings.keptApps[$0] == uuid } == true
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
            let header = NSMenuItem.sectionHeader(title: group.title)
            header.representedObject = group.actions
            menu.addItem(header)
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
        if let display = displayAtPointer() { adapt(menu, to: display, tiled: tiler.displays) }
    }

    /// Shows only what suits the display the menu is opened on.
    private func adapt(_ menu: NSMenu, to display: Display, tiled: Set<CGDirectDisplayID>) {
        for item in menu.items {
            if let action = item.representedObject as? SnapAction {
                item.isHidden = !action.isInMenu(on: display, tiled: tiled)
                item.title = action.title(on: display)
            } else if let group = item.representedObject as? [SnapAction] {
                item.isHidden = !group.contains { $0.isInMenu(on: display, tiled: tiled) }
            }
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(performItem) else { return true }
        guard let action = item.representedObject as? SnapAction else { return false }
        if action.isSwitch {
            // The menu bar belongs to the display the pointer is on.
            item.state = displayAtPointer().map { isOn(action, on: $0) } == true ? .on : .off
            if SystemTiling.isStageManagerOn { return false }
        }
        return access.trusted && (!action.needsTiling || tiler.isOn)
    }

    @objc private func performItem(_ item: NSMenuItem) {
        guard let action = item.representedObject as? SnapAction else { return }
        if action.isSwitch { toggle(action, on: displayAtPointer()) } else { perform(action) }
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
