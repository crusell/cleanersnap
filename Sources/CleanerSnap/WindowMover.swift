import ApplicationServices
import Dispatch
import SnapCore
import Synchronization

/// Moves other apps' windows through Accessibility. Those calls wait for the other app,
/// so they all run on this actor's own queue and never on the main thread.
actor WindowMover {
    nonisolated enum Outcome: String, Sendable {
        case moved
        /// No window, not a standard window, full screen, nothing to do, or the app is not answering.
        case cannotMove
        /// The job waited so long behind a hung app that moving a window now would surprise.
        case stale
        /// The window floats now, or is tiled again.
        case floats, tilesAgain
    }

    private struct NotAnswering: Error {}

    struct Move {
        let window: AXUIElement
        let pid: pid_t
        let target: CGRect
        let display: Display
        let resizes: Bool
        /// Only a snap is remembered, with the frame the window had before it.
        let snapsFrom: CGRect?
        /// The app may still be ending the user's drag, and undo the move with it.
        var endsDrag = false
        /// The frame after the first look; nil if the app was too busy to finish the move.
        var seen: CGRect?
    }

    let queue = DispatchSerialQueue(label: "ax", qos: .userInteractive)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    var table = RestoreTable<AXUIElement>() {
        didSet {
            let frames = table.snapped
            snapped.withLock { $0 = frames }
        }
    }
    /// A copy of where windows were snapped, for `isSnapped`.
    private let snapped = Mutex<[(pid: pid_t, frame: CGRect)]>([])
    /// Apps that did not answer, left alone until the given time.
    var skipped: [pid_t: ContinuousClock.Instant] = [:]
    /// Moves waiting for their second look, by number.
    private var unsettled: [Int: Move] = [:]
    private var count = 0
    var tiles = Tiles()
    /// An app that has just started may not answer, and shortcuts must not wait for it.
    let observing = DispatchQueue(label: "observing", qos: .utility)

    init() {
        // On the system-wide element this is the timeout for every element in the process.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.4)
    }

    nonisolated func onQueue(_ body: @escaping @Sendable (isolated WindowMover) -> Void) {
        queue.async { self.assumeIsolated { body($0) } }
    }

    /// Acts on the app's focused window. `done` is called on the mover's queue.
    nonisolated func perform(_ action: SnapAction, pid: pid_t, displays: [Display], done: @escaping @Sendable (Outcome) -> Void) {
        let asked = ContinuousClock.now
        onQueue { mover in
            guard .now - asked < .seconds(1) else { return done(.stale) }
            done(mover.answering(pid) { try mover.move(action, pid: pid, displays: displays) } ?? .cannotMove)
        }
    }

    /// The display that holds the app's focused window; nil if there is none.
    nonisolated func findDisplay(pid: pid_t, displays: [Display], done: @escaping @Sendable (Display?) -> Void) {
        onQueue { mover in
            let frame = mover.answering(pid) {
                let window: AXUIElement? = try mover.value(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute)
                return try window.flatMap { try mover.frame(of: $0) }
            }
            done((frame ?? nil).flatMap { displays.holding($0) })
        }
    }

    /// Whether a window of the app at this frame was probably put there by CleanerSnap. Answers at once, on any thread.
    nonisolated func isSnapped(pid: pid_t, at frame: CGRect) -> Bool {
        snapped.withLock { $0.contains { $0.pid == pid && $0.frame.isClose(to: frame) } }
    }

    /// Puts a window that was just dragged to an edge where it belongs.
    nonisolated func drop(_ window: DragWindow, into zone: Zone) {
        attempt(pid: window.pid, tries: 25) { try $0.drop(window, into: zone) }
    }

    /// Gives a snapped window that is being dragged away its earlier size.
    nonisolated func restoreSize(of window: DragWindow, grabbedAt x: CGFloat, limit: CGSize) {
        attempt(pid: window.pid) { try $0.restoreSize(of: window, grabbedAt: x, limit: limit) }
    }

    /// An app may know a moment later than WindowServer where its window is,
    /// so a body that returns false is tried again every 20 ms.
    private nonisolated func attempt(pid: pid_t, tries: Int = 5, delay: Double = 0,
                                     _ body: @escaping @Sendable (isolated WindowMover) throws -> Bool) {
        let due = DispatchTime.now() + delay
        queue.asyncAfter(deadline: due) {
            self.assumeIsolated { mover in
                guard .now() < due + 1, mover.answering(pid, { try body(mover) }) == false, tries > 1 else { return }
                mover.attempt(pid: pid, tries: tries - 1, delay: 0.02, body)
            }
        }
    }

    /// The app has quit.
    nonisolated func forget(pid: pid_t) {
        onQueue { mover in
            mover.table.removeAll(pid: pid)
            mover.skipped[pid] = nil
            mover.stopObserving(pid)
        }
    }

    /// Runs `body` unless the app failed to answer in the last two seconds; nil if it does not answer now.
    func answering<T>(_ pid: pid_t, _ body: () throws -> T) -> T? {
        if let until = skipped[pid], .now < until { return nil }
        skipped[pid] = nil
        do {
            return try body()
        } catch {
            skipped[pid] = .now + .seconds(2)
            return nil
        }
    }

    // MARK: Moving

    private func move(_ action: SnapAction, pid: pid_t, displays: [Display]) throws -> Outcome {
        let app = AXUIElementCreateApplication(pid)
        guard let window: AXUIElement = try value(app, kAXFocusedWindowAttribute),
              try isMovable(window), let current = try frame(of: window) else { return .cannotMove }
        if let done = try tile(action, window, at: current, displays: displays) { return done }
        let snappedTo = table.target(for: window, at: current)
        guard let (target, display) = Targets.destination(for: action, frame: current, snappedTo: snappedTo,
                                                          earlier: table.earlier(for: window), displays: displays)
        else { return .cannotMove }

        // Centring, or taking a free window to the next display, is not a snap: dragging it later must not resize it.
        let snaps = Targets.rect(for: action, on: display) != nil || action == .nextDisplay && snappedTo != nil
        let move = Move(window: window, pid: pid, target: target, display: display,
                        resizes: try action != .centre && isSettable(window, kAXSizeAttribute), snapsFrom: snaps ? current : nil)
        if start(move), action == .restore { table.remove(window) }
        return .moved
    }

    func isMovable(_ window: AXUIElement) throws -> Bool {
        try value(window, kAXSubroleAttribute) == kAXStandardWindowSubrole && !isFullScreen(window)
            && isSettable(window, kAXPositionAttribute)
    }

    func isFullScreen(_ window: AXUIElement) throws -> Bool { try value(window, "AXFullScreen") == true }

    /// False if the app was too busy to finish the move now.
    @discardableResult
    private func start(_ move: Move) -> Bool {
        var move = move
        // It answered until now, so a timeout here means it is busy resizing. The second look finishes the move.
        move.seen = try? put(move)
        lookAgain(at: move)
        return move.seen != nil
    }

    private func drop(_ dragged: DragWindow, into zone: Zone) throws -> Bool {
        // The event tap hears of the release before everyone else.
        if Self.isButtonDown { return false }
        guard let target = Targets.rect(for: zone.action, on: zone.display),
              let bounds = WindowProbe.frame(of: dragged.id) else { return true }
        let app = AXUIElementCreateApplication(dragged.pid)
        let focused: AXUIElement? = try value(app, kAXFocusedWindowAttribute)
        var window = focused
        if try focused.flatMap({ try frame(of: $0) })?.isClose(to: bounds) != true {
            let all: [AXUIElement] = try value(app, kAXWindowsAttribute) ?? []
            window = try all.first { try frame(of: $0)?.isClose(to: bounds) == true }
        }
        guard let window else { return false }
        guard try isMovable(window) else { return true }
        // Flicked from one snap to another, it never got its earlier size back, so that is still the one to remember.
        let from = table.earlier(for: window, at: dragged.frame) ?? bounds
        start(Move(window: window, pid: dragged.pid, target: target, display: zone.display,
                   resizes: try isSettable(window, kAXSizeAttribute), snapsFrom: from, endsDrag: true))
        return true
    }

    private func restoreSize(of dragged: DragWindow, grabbedAt x: CGFloat, limit: CGSize) throws -> Bool {
        let candidates = table.windows(pid: dragged.pid, snappedAt: dragged.frame)
        guard !candidates.isEmpty, let bounds = WindowProbe.frame(of: dragged.id) else { return true }
        // It is moving, so its frame cannot be matched exactly. Windows may have been snapped on top of each other:
        // the dragged one is the one that has left.
        let window = try candidates.first {
            guard let frame = try frame(of: $0) else { return false }
            return !frame.isClose(to: dragged.frame)
                && frame.isClose(to: CGRect(origin: frame.origin, size: bounds.size))
                && hypot(frame.minX - bounds.minX, frame.minY - bounds.minY) < 100
        }
        guard let window, let earlier = table.earlier(for: window)?.size else { return false }
        unsettled = unsettled.filter { $0.value.window != window }
        if try isSettable(window, kAXSizeAttribute) {
            do {
                try withoutAnimation(AXUIElementCreateApplication(dragged.pid)) {
                    try set(window, size: CGSize(width: min(earlier.width, limit.width), height: min(earlier.height, limit.height)))
                    guard let now = try frame(of: window) else { return }
                    let before = CGRect(origin: now.origin, size: dragged.frame.size)
                    try set(window, position: CGPoint(x: Placement.dragAway(frame: before, width: now.width, grabbedAt: x), y: now.minY))
                }
            } catch {
                // Busy resizing, as in `start`. Skipping the app now would lose the drop that may end this drag.
                return true
            }
        }
        table.remove(window)
        return true
    }

    /// Moves the window and returns the frame it took.
    func put(_ move: Move) throws -> CGRect? {
        let window = move.window, target = move.target
        unsettled = unsettled.filter { $0.value.window != window }
        var result: CGRect?
        try withoutAnimation(AXUIElementCreateApplication(move.pid)) {
            if move.resizes {
                try set(window, position: target.origin)
                try set(window, size: target.size)
                try set(window, position: target.origin)
                // The size may have been limited by the display the window was on until now.
                // AppKit always stops 1 pt above the Dock, which is not worth another resize.
                if let size = try frame(of: window)?.size,
                   abs(size.width - target.width) > 2 || abs(size.height - target.height) > 2 {
                    try set(window, size: target.size)
                }
            }
            result = try frame(of: window).map { try align($0, move) }
            // AppKit does not shrink a window that reaches below the screen. Now that it is inside, it may.
            if move.resizes, let size = result?.size, size.height > target.height + 2 {
                try set(window, size: target.size)
                result = try frame(of: window).map { try align($0, move) }
            }
        }
        if let result, let from = move.snapsFrom {
            table.record(window, pid: move.pid, from: from, to: target)
            table.settle(window, at: result)
        }
        return result
    }

    /// Puts a window that took another size than the target's where that size belongs.
    private func align(_ frame: CGRect, _ move: Move) throws -> CGRect {
        let origin = origin(for: frame, move)
        if frame.origin == origin { return frame }
        try set(move.window, position: origin)
        return try self.frame(of: move.window) ?? frame
    }

    private func origin(for frame: CGRect, _ move: Move) -> CGPoint {
        Placement.resolve(actual: frame.size, target: move.target, display: move.display).origin
    }

    static var isButtonDown: Bool { CGEventSource.buttonState(.combinedSessionState, button: .left) }

    /// Some apps change size a moment after they were asked to.
    private func lookAgain(at move: Move) {
        count += 1
        let id = count
        unsettled[id] = move
        queue.asyncAfter(deadline: .now() + 0.1) {
            self.assumeIsolated { mover in
                guard let move = mover.unsettled.removeValue(forKey: id) else { return }
                _ = mover.answering(move.pid) { try mover.settle(move) }
            }
        }
    }

    private func settle(_ move: Move) throws {
        guard let seen = move.seen else { return _ = try put(move) }
        guard var frame = try frame(of: move.window), frame != seen else { return }
        if move.endsDrag, !Self.isButtonDown, !frame.isClose(to: seen), !frame.isClose(to: move.target) {
            var again = move
            again.endsDrag = false
            start(again)
            return
        }
        if frame.size != seen.size {
            try withoutAnimation(AXUIElementCreateApplication(move.pid)) { frame = try align(frame, move) }
        } else if frame.origin != origin(for: frame, move) {
            return  // The user is already dragging it.
        }
        if move.snapsFrom != nil { table.settle(move.window, at: frame) }
    }

    /// Apps with this attribute on, set by assistive tools, animate every step of a move.
    private func withoutAnimation(_ app: AXUIElement, _ body: () throws -> Void) throws {
        let attribute = "AXEnhancedUserInterface"
        guard try value(app, attribute) == true else { return try body() }
        defer { try? set(app, attribute, kCFBooleanTrue) }
        try set(app, attribute, kCFBooleanFalse)
        try body()
    }

    // MARK: Accessibility. Only an app that does not answer is an error; anything else it refuses is nil or ignored.

    func value<T>(_ element: AXUIElement, _ attribute: String) throws -> T? {
        var result: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
        if error == .cannotComplete { throw NotAnswering() }
        return error == .success ? result as? T : nil
    }

    func isSettable(_ element: AXUIElement, _ attribute: String) throws -> Bool {
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .cannotComplete { throw NotAnswering() }
        return settable.boolValue
    }

    func frame(of window: AXUIElement) throws -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position: AXValue = try value(window, kAXPositionAttribute),
              let extent: AXValue = try value(window, kAXSizeAttribute),
              AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private func set(_ element: AXUIElement, _ attribute: String, _ value: CFTypeRef?) throws {
        guard let value else { return }
        if AXUIElementSetAttributeValue(element, attribute as CFString, value) == .cannotComplete { throw NotAnswering() }
    }

    private func set(_ window: AXUIElement, position: CGPoint) throws {
        var position = position
        try set(window, kAXPositionAttribute, AXValueCreate(.cgPoint, &position))
    }

    private func set(_ window: AXUIElement, size: CGSize) throws {
        var size = size
        try set(window, kAXSizeAttribute, AXValueCreate(.cgSize, &size))
    }
}
