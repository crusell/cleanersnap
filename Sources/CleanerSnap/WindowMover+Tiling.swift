import ApplicationServices
import SnapCore

/// What the mover knows about windows on tiled displays.
nonisolated struct Tiles {
    struct Tile {
        var window: AXUIElement
        let pid: pid_t
        /// Before it was tiled.
        var earlier: CGRect
        var isFloating = false
        /// It did not get smaller than this when it was asked to.
        var least = CGSize.zero
        /// Where it was asked to go a second time, as it was still too large: the app may only have been slow.
        var askedAgain: CGRect?
        /// Where it was last asked to go, and what it made of that.
        var target: CGRect?
        var took = CGRect.null
        /// Set until a later pass has seen where the window ended up: some apps resize late.
        var asked: ContinuousClock.Instant?
        /// When it was put back after something else had moved it.
        var corrections: [ContinuousClock.Instant] = []
        /// Passes in a row in which its app did not answer or did not know where the window was.
        var misses = 0

        /// Whether the size shows that the window needs more room than was known.
        mutating func learn(_ size: CGSize, askedFor target: CGSize) -> Bool {
            let before = least
            if size.width > target.width + 2 { least.width = max(least.width, size.width) }
            if size.height > target.height + 2 { least.height = max(least.height, size.height) }
            return least.width > before.width + 2 || least.height > before.height + 2
        }
    }

    var tiled: Set<CGDirectDisplayID> = []
    var orders: [CGDirectDisplayID: TileOrder] = [:]
    var known: [CGWindowID: Tile] = [:]
    /// Windows that could not be tiled so far, with the number of tries. `giveUp` is until they leave the screen.
    var tries: [CGWindowID: Int] = [:]
    /// Windows that are not new any more; nil before the first pass. With the windows on screen then, and tries to move a new one.
    var old: Set<CGWindowID>?
    var before: [ScreenWindow] = []
    var sends: [CGWindowID: Int] = [:]
    /// The tiles on screen in the last pass.
    var shown: [ScreenWindow] = []
    /// Everything on screen at the last look, how often that has changed since the last pass, and when windows last slid.
    var seen: [ScreenWindow] = []
    var changes = 0
    var slid: ContinuousClock.Instant?
    var observers: [pid_t: AXObserver] = [:]
    /// What the observers hand to their callback.
    var context: UInt = 0

    static let giveUp = 10
}

/// Everything one pass goes by.
nonisolated struct TilePass: Sendable {
    var displays: [Display]
    var tiled: Set<CGDirectDisplayID>
    var apps: Set<pid_t>
    /// Where new windows of some apps go.
    var kept: [pid_t: CGDirectDisplayID]
    /// Apps whose new windows float.
    var floating: Set<pid_t>
    /// Where the mouse button was released after a drag.
    var released: CGPoint?
    var changedSpace: Bool
    /// Windows that are gone, though WindowServer may still be fading them out.
    var closed: [Closed]

    /// Only ever compared, on the mover's queue.
    struct Closed: @unchecked Sendable { let window: AXUIElement }

    struct Result: Sendable {
        /// False if the mouse button was down or windows were still moving, so nothing was done.
        var isDone = true
        /// Seconds until another pass is needed.
        var again: Double?
    }
}

/// Tiling has no events of its own: each pass compares the windows on screen with where they belong.
/// A missed or doubled notification is therefore made good by the next pass.
extension WindowMover {
    nonisolated func arrange(_ pass: TilePass, done: @escaping @Sendable (TilePass.Result) -> Void) {
        onQueue { done($0.arrange(pass)) }
    }

    nonisolated func stopTiling() {
        onQueue { mover in
            for pid in mover.tiles.observers.keys { mover.stopObserving(pid) }
            for id in mover.tiles.known.keys { mover.letGo(id) }
            mover.tiles = Tiles()
        }
    }

    func stopObserving(_ pid: pid_t) {
        guard let observer = tiles.observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    /// `context` is handed to the observers' callback, which runs on the main thread.
    nonisolated func startTiling(context: UInt) {
        onQueue { $0.tiles.context = context }
    }

    nonisolated func observe(_ pid: pid_t, callback: @escaping AXObserverCallback, context: UInt, tries: Int = 60, done: @escaping @Sendable () -> Void) {
        observing.async {
            var created: AXObserver?
            guard AXObserverCreate(pid, callback, &created) == .success, let created else { return }
            nonisolated(unsafe) let observer = created
            let app = AXUIElementCreateApplication(pid)
            for name in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
                         kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
                         kAXApplicationHiddenNotification, kAXApplicationShownNotification] {
                if AXObserverAddNotification(observer, app, name as CFString, UnsafeMutableRawPointer(bitPattern: context)) == .cannotComplete {
                    guard tries > 1 else { return }
                    return self.observing.asyncAfter(deadline: .now() + 1) {
                        self.observe(pid, callback: callback, context: context, tries: tries - 1, done: done)
                    }
                }
            }
            self.onQueue { mover in
                // Tiling may have been turned off since.
                guard mover.tiles.context != 0, mover.tiles.observers[pid] == nil else { return }
                CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
                mover.tiles.observers[pid] = observer
                for tile in mover.tiles.known.values where tile.pid == pid { mover.observeClosing(tile) }
                done()
            }
        }
    }

    private func observeClosing(_ tile: Tiles.Tile) {
        guard let observer = tiles.observers[tile.pid] else { return }
        AXObserverAddNotification(observer, tile.window, kAXUIElementDestroyedNotification as CFString, UnsafeMutableRawPointer(bitPattern: tiles.context))
    }

    // MARK: A pass

    private func arrange(_ pass: TilePass) -> TilePass.Result {
        let stopped = tiles.tiled.subtracting(pass.tiled)
        tiles.tiled = pass.tiled
        for window in tiles.shown {
            guard let display = pass.displays.holding(window.frame), stopped.contains(display.id) else { continue }
            letGo(window.id)
        }
        // On a locked screen apps do not tell where their windows are.
        guard !pass.tiled.isEmpty, !Self.isLocked else { return .init() }
        if Self.isButtonDown { return .init(isDone: false, again: pass.released == nil ? 0.1 : 0.02) }
        var again: Double?
        func retry(_ seconds: Double?) { again = [again, seconds].compactMap(\.self).min() }

        var list = WindowProbe.onScreen().filter { window in
            pass.apps.contains(window.pid) && pass.displays.contains { $0.frame.intersects(window.frame) }
        }
        if let wait = unsteady(list, dropped: pass.released != nil) { return .init(isDone: false, again: wait) }
        let ids = Set(list.map(\.id))
        let sent = sendNew(list, pass)
        if !sent.isEmpty {
            // They are tiled once they have arrived.
            list.removeAll { sent.contains($0.id) }
            retry(0.05)
        }
        func home(_ window: ScreenWindow) -> CGDirectDisplayID? {
            pass.displays.holding(window.frame).map(\.id).flatMap { pass.tiled.contains($0) ? $0 : nil }
        }
        for window in list where tiles.known[window.id] == nil && tiles.tries[window.id, default: 0] < Tiles.giveUp && home(window) != nil {
            retry(recognise(window, in: list, floats: pass.floating.contains(window.pid)))
        }
        if !pass.changedSpace { followTabs(list, ids, home: home) }
        forgetClosed(ids)
        for id in ids {
            guard let window = tiles.known[id]?.window, pass.closed.contains(where: { $0.window == window }) else { continue }
            forget(id)
            tiles.tries[id] = Tiles.giveUp
        }
        tiles.shown = list.filter { tiles.known[$0.id] != nil }
        let tiled = tiles.shown.filter { tiles.known[$0.id]?.isFloating == false }
        if let point = pass.released { swap(tiled, at: point, home: home) }

        for display in pass.displays where pass.tiled.contains(display.id) {
            if isFullScreenSpace(list.filter { home($0) == display.id }, on: display) { continue }
            let windows = tiled.filter { home($0) == display.id }
            let least = tiles.known.mapValues(\.least)
            for (id, target) in tiles.orders[display.id, default: TileOrder()].layout(windows.map(\.id), on: display, least: least) {
                guard let window = windows.first(where: { $0.id == id }) else { continue }
                retry(place(window, target, on: display, in: list))
            }
        }
        return .init(again: again)
    }

    /// Sends new windows of kept apps to their display. Returns those that are on their way.
    private func sendNew(_ list: [ScreenWindow], _ pass: TilePass) -> Set<CGWindowID> {
        // Windows that are minimised or on other Spaces are not new when they appear.
        let old = tiles.old ?? WindowProbe.all()
        // One that could not be moved yet is still new in the next pass.
        var sent: Set<CGWindowID> = [], waiting: Set<CGWindowID> = []
        for window in list where !old.contains(window.id) {
            guard let id = pass.kept[window.pid], let to = pass.displays.first(where: { $0.id == id }),
                  let from = pass.displays.holding(window.frame), from.id != id,
                  pass.released == nil,  // a tab just dragged out of its window belongs where it was dropped
                  // A new tab stays with its window.
                  !tiles.before.contains(where: { $0.pid == window.pid && $0.frame.isClose(to: window.frame) && !list.map(\.id).contains($0.id) })
            else { continue }
            let tries = tiles.sends[window.id, default: 0] + 1
            tiles.sends[window.id] = tries
            let isDone = answering(window.pid) {
                let found = try matches(window, in: list)
                // Dialogs stay where they are.
                guard let element = try found.first(where: isMovable) else { return !found.isEmpty }
                let target = Placement.nextDisplay(frame: window.frame, from: from, to: to)
                _ = try put(Move(window: element, pid: window.pid, target: target, display: to,
                                 resizes: isSettable(element, kAXSizeAttribute), snapsFrom: nil))
                sent.insert(window.id)
                return true
            }
            if isDone != true {
                sent.insert(window.id)
                if tries < Tiles.giveUp { waiting.insert(window.id) }
            }
        }
        tiles.old = old.union(list.map(\.id)).subtracting(waiting)
        tiles.sends = tiles.sends.filter { waiting.contains($0.key) }
        tiles.before = list
        return sent
    }

    /// While the Space changes, WindowServer lists the windows of both and slides them across the screen.
    /// So a pass needs two looks that agree, and more time after windows have slid. Returns how long to wait.
    private func unsteady(_ list: [ScreenWindow], dropped: Bool) -> Double? {
        if list != tiles.seen, tiles.changes < 100 {
            let slides = list.contains { new in
                tiles.seen.contains { $0.id == new.id && $0.frame.size == new.frame.size && $0.frame.origin != new.frame.origin }
                    && tiles.known[new.id]?.took.isClose(to: new.frame) != true
            }
            if slides, !dropped { tiles.slid = .now }
            tiles.seen = list
            tiles.changes += 1
            return 0.025
        }
        if let slid = tiles.slid, .now - slid < .milliseconds(150) { return 0.05 }
        tiles.slid = nil
        tiles.changes = 0
        return nil
    }

    /// Finds the Accessibility side of a window. Returns when to try again.
    private func recognise(_ window: ScreenWindow, in list: [ScreenWindow], floats: Bool) -> Double? {
        if let until = skipped[window.pid], .now < until { return 2.1 }
        let tries = tiles.tries[window.id, default: 0] + 1
        tiles.tries[window.id] = tries
        return answering(window.pid) {
            let candidates = try matches(window, in: list)
            guard let element = try candidates.first(where: isTileable) else {
                // Dialogs and fixed sizes stay free. A full-screen window may come back later.
                if try candidates.contains(where: isFullScreen) {
                    tiles.tries[window.id] = nil
                } else if !candidates.isEmpty {
                    tiles.tries[window.id] = Tiles.giveUp
                }
                return candidates.isEmpty && tries < Tiles.giveUp ? 0.1 : nil
            }
            tiles.tries[window.id] = nil
            var tile = Tiles.Tile(window: element, pid: window.pid, earlier: table.earlier(for: element, at: window.frame) ?? window.frame)
            tile.isFloating = floats
            tiles.known[window.id] = tile
            observeClosing(tile)
            return nil
        } ?? (tries < Tiles.giveUp ? 2.1 : nil)
    }

    /// The app's windows at that place which no other window on screen is known by.
    private func matches(_ window: ScreenWindow, in list: [ScreenWindow]) throws -> [AXUIElement] {
        let taken = list.filter { $0.id != window.id }.compactMap { tiles.known[$0.id]?.window }
        let all: [AXUIElement] = try value(AXUIElementCreateApplication(window.pid), kAXWindowsAttribute) ?? []
        return try all.filter { try !taken.contains($0) && frame(of: $0)?.isClose(to: window.frame) == true }
    }

    private func isTileable(_ window: AXUIElement) throws -> Bool {
        guard try isMovable(window), try isSettable(window, kAXSizeAttribute) else { return false }
        // Panels such as Finder's copy window can be resized but not zoomed. A window without the button is tiled.
        let zoom: AXUIElement? = try value(window, kAXZoomButtonAttribute)
        return try zoom.map { try value($0, kAXEnabledAttribute) != false } ?? true
    }

    /// Each tab is a window of its own, and only the selected one is on screen.
    private func followTabs(_ list: [ScreenWindow], _ ids: Set<CGWindowID>, home: (ScreenWindow) -> CGDirectDisplayID?) {
        for new in list where tiles.known[new.id] != nil && !tiles.shown.contains(where: { $0.id == new.id }) {
            guard let old = tiles.shown.first(where: { !ids.contains($0.id) && $0.pid == new.pid && $0.frame.isClose(to: new.frame) }),
                  let tile = tiles.known[old.id] else { continue }
            // Two windows that both have a place may have become tabs, or the Space has changed. Then no other window stays.
            let display = home(new)
            let stays = tiles.shown.contains { ids.contains($0.id) && home($0) == display }
            guard let display, tiles.orders[display]?.replace(old.id, with: new.id, evenIfPlaced: stays) == true else { continue }
            tiles.known[new.id]?.earlier = tile.earlier
            tiles.known[new.id]?.isFloating = tile.isFloating
            tiles.known[new.id]?.least = tile.least
        }
    }

    /// Minimised windows and those on other Spaces still exist.
    private func forgetClosed(_ onScreen: Set<CGWindowID>) {
        // An app may use a window again for something else.
        tiles.tries = tiles.tries.filter { onScreen.contains($0.key) }
        let hidden = Set(tiles.known.keys).subtracting(onScreen)
        guard !hidden.isEmpty else { return }
        for id in hidden.subtracting(WindowProbe.existing(hidden)) { forget(id) }
    }

    /// The window stays where it is, as if it had been snapped there, so Restore still works.
    private func letGo(_ id: CGWindowID) {
        guard let tile = tiles.known.removeValue(forKey: id), !tile.isFloating, tile.target != nil else { return }
        table.record(tile.window, pid: tile.pid, from: tile.earlier, to: tile.took)
    }

    private func forget(_ id: CGWindowID) {
        tiles.known[id] = nil
        for display in tiles.orders.keys { tiles.orders[display]?.remove(id) }
    }

    /// A tile dropped on another one trades places with it.
    private func swap(_ windows: [ScreenWindow], at point: CGPoint, home: (ScreenWindow) -> CGDirectDisplayID?) {
        guard let dragged = windows.first(where: {
            guard let tile = tiles.known[$0.id], tile.target != nil else { return false }
            return abs($0.frame.width - tile.took.width) < 2 && abs($0.frame.height - tile.took.height) < 2
                && !$0.frame.isClose(to: tile.took)
        }), let display = home(dragged), let order = tiles.orders[display] else { return }
        let other = windows.first {
            $0.id != dragged.id && !order.filling.contains($0.id) && home($0) == display && tiles.known[$0.id]?.target?.contains(point) == true
        }
        if let other { tiles.orders[display]?.swap(dragged.id, other.id) }
    }

    /// macOS shows a full-screen Space there, which is not ours to arrange. Only windows that reach the bottom
    /// of the screen and are not where a pass put them are asked.
    private func isFullScreenSpace(_ windows: [ScreenWindow], on display: Display) -> Bool {
        windows.contains { window in
            let tile = tiles.known[window.id]
            guard window.frame.maxY >= display.frame.maxY - 1, window.frame.minY <= display.visible.minY + 1,
                  tile?.took.isClose(to: window.frame) != true else { return false }
            return answering(window.pid) {
                try (tile.map { [$0.window] } ?? matches(window, in: windows)).contains(where: isFullScreen)
            } ?? false
        }
    }

    /// Returns when to look again.
    private func place(_ window: ScreenWindow, _ target: CGRect, on display: Display, in list: [ScreenWindow]) -> Double? {
        guard var tile = tiles.known[window.id] else { return nil }
        defer { tiles.known[window.id] = tile }
        let now = ContinuousClock.now
        if tile.target == target {
            if let asked = tile.asked {
                guard now - asked > .milliseconds(350) else { return 0.4 }
                tile.asked = nil
                let isTooLarge = window.frame.width > target.width + 20 || window.frame.height > target.height + 20
                if isTooLarge, answering(tile.pid, { try isFullScreen(tile.window) }) != false { return nil }
                var informed = tile
                if informed.learn(window.frame.size, askedFor: target.size) {
                    if tile.askedAgain == target {
                        tile = informed
                        tile.askedAgain = nil
                        return 0
                    }
                    tile.askedAgain = target
                    tile.target = nil  // so that this is no correction
                } else if isTooLarge || target.insetBy(dx: -20, dy: -20).contains(window.frame) {
                    tile.took = window.frame
                    return nil
                }
            } else if window.frame.isClose(to: tile.took) {
                return nil
            }
        }
        let placed: Double?? = answering(tile.pid) {
            // After a drag the app may know a moment later than WindowServer where its window is,
            // and while a window is animated WindowServer does not give its real frame.
            if try frame(of: tile.window)?.isClose(to: window.frame) != true {
                if let found = try matches(window, in: list).first(where: isMovable) {
                    tile.window = found
                } else if let other = try mixedUp(with: window, in: list), let found = tiles.known[other]?.window {
                    tiles.known[other]?.window = tile.window
                    tile.window = found
                } else {
                    tile.misses += 1
                    return tile.misses < 25 ? 0.02 : nil
                }
            }
            if try isFullScreen(tile.window) { return nil }
            if tile.target == target {
                tile.corrections = tile.corrections.filter { now - $0 < .seconds(2) } + [now]
                if tile.corrections.count > 3 {
                    // Something keeps moving it, and it is not worth a fight.
                    tile.isFloating = true
                    return 0
                }
            }
            tile.took = try put(Move(window: tile.window, pid: tile.pid, target: target, display: display, resizes: true, snapsFrom: nil)) ?? target
            table.remove(tile.window)
            tile.misses = 0
            tile.target = target
            tile.asked = .now
            return 0.4
        }
        if let placed { return placed }
        // Not answering, or busy resizing.
        tile.target = nil
        tile.misses += 1
        return tile.misses < 5 ? 2.1 : nil
    }

    /// Windows of one app that were at the same place may have been taken for each other.
    /// The one that is known by the element at this window's place, though it is somewhere else itself.
    private func mixedUp(with window: ScreenWindow, in list: [ScreenWindow]) throws -> CGWindowID? {
        try list.first {
            guard $0.pid == window.pid, $0.id != window.id, !$0.frame.isClose(to: window.frame), let tile = tiles.known[$0.id] else { return false }
            return try frame(of: tile.window)?.isClose(to: window.frame) == true
        }?.id
    }

    // MARK: Actions

    /// What an action does to a window on a tiled display. nil if it does what it does elsewhere.
    /// The pass that follows moves the windows.
    func tile(_ action: SnapAction, _ window: AXUIElement, at frame: CGRect, displays: [Display]) throws -> Outcome? {
        guard let i = displays.index(holding: frame), tiles.tiled.contains(displays[i].id),
              let id = tiles.known.first(where: { $0.value.window == window })?.key, var tile = tiles.known[id] else { return nil }
        let display = displays[i]
        var order = tiles.orders[display.id, default: TileOrder()]
        defer { tiles.orders[display.id] = order }
        if action == .float {
            tile.isFloating.toggle()
            tile.target = nil
            tile.asked = nil
            tile.corrections = []
            tile.least = .zero
            if tile.isFloating {
                order.restore(id)
                // Back to the size it had.
                let target = Placement.nextDisplay(frame: tile.earlier, from: display, to: display)
                _ = try put(Move(window: tile.window, pid: tile.pid, target: target, display: display, resizes: true, snapsFrom: nil))
            } else {
                tile.earlier = frame
            }
            tiles.known[id] = tile
            return tile.isFloating ? .floats : .tilesAgain
        }
        if tile.isFloating || action == .nextDisplay { return nil }
        let shown = tiles.shown.filter { tiles.known[$0.id]?.isFloating == false && displays.index(holding: $0.frame) == i }.map(\.id)
        let count = shown.count
        switch action {
        case .makeMain: order.makeMain(id, among: shown)
        case .leftHalf where count > 1: order.resize(by: -0.05, count: count, on: display)
        case .rightHalf where count > 1: order.resize(by: 0.05, count: count, on: display)
        case .maximise: order.fill(id, among: shown)
        case .restore where order.filling.contains(id): order.restore(id)
        default: return .cannotMove
        }
        return .moved
    }

    private static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
    }
}
