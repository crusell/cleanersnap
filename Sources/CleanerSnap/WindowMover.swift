import ApplicationServices
import Dispatch
import SnapCore

/// Moves other apps' windows through Accessibility. Those calls wait for the other app,
/// so they all run on this actor's own queue and never on the main thread.
actor WindowMover {
    nonisolated enum Outcome: String, Sendable {
        case moved
        /// No window, not a standard window, full screen, nothing to do, or the app is not answering.
        case cannotMove
        /// The job waited so long behind a hung app that moving a window now would surprise.
        case stale
    }

    private struct NotAnswering: Error {}

    private struct Move {
        let window: AXUIElement
        let pid: pid_t
        let target: CGRect
        let display: Display
        let resizes: Bool
        /// Only a snap is remembered, with the frame the window had before it.
        let snapsFrom: CGRect?
        /// The frame after the first look; nil if the app was too busy to finish the move.
        var seen: CGRect?
    }

    private let queue = DispatchSerialQueue(label: "ax", qos: .userInteractive)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var table = RestoreTable<AXUIElement>()
    /// Apps that did not answer, left alone until the given time.
    private var skipped: [pid_t: ContinuousClock.Instant] = [:]
    /// Moves waiting for their second look, by number.
    private var unsettled: [Int: Move] = [:]
    private var count = 0

    init() {
        // On the system-wide element this is the timeout for every element in the process.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.4)
    }

    /// Acts on the app's focused window. `done` is called on the mover's queue.
    nonisolated func perform(_ action: SnapAction, pid: pid_t, displays: [Display], done: @escaping @Sendable (Outcome) -> Void) {
        let asked = ContinuousClock.now
        queue.async {
            self.assumeIsolated { mover in
                guard .now - asked < .seconds(1) else { return done(.stale) }
                let moved = mover.answering(pid) { try mover.move(action, pid: pid, displays: displays) }
                done(moved == true ? .moved : .cannotMove)
            }
        }
    }

    /// The app has quit.
    nonisolated func forget(pid: pid_t) {
        queue.async {
            self.assumeIsolated { mover in
                mover.table.removeAll(pid: pid)
                mover.skipped[pid] = nil
            }
        }
    }

    /// Runs `body` unless the app failed to answer in the last two seconds; nil if it does not answer now.
    private func answering<T>(_ pid: pid_t, _ body: () throws -> T) -> T? {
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

    private func move(_ action: SnapAction, pid: pid_t, displays: [Display]) throws -> Bool {
        let app = AXUIElementCreateApplication(pid)
        guard let window: AXUIElement = try value(app, kAXFocusedWindowAttribute),
              try value(window, kAXSubroleAttribute) == kAXStandardWindowSubrole,
              try value(window, "AXFullScreen") != true,
              try isSettable(window, kAXPositionAttribute),
              let current = try frame(of: window) else { return false }
        let snappedTo = table.target(for: window, at: current)
        guard let (target, display) = Targets.destination(for: action, frame: current, snappedTo: snappedTo,
                                                          earlier: table.earlier(for: window), displays: displays)
        else { return false }

        unsettled = unsettled.filter { $0.value.window != window }
        // Centring, or taking a free window to the next display, is not a snap: dragging it later must not resize it.
        let snaps = Targets.rect(for: action, in: display.visible) != nil || action == .nextDisplay && snappedTo != nil
        var move = Move(window: window, pid: pid, target: target, display: display,
                        resizes: try action != .centre && isSettable(window, kAXSizeAttribute), snapsFrom: snaps ? current : nil)
        // It answered until now, so a timeout here means it is busy resizing. The second look finishes the move.
        move.seen = try? put(move)
        if action == .restore, move.seen != nil { table.remove(window) }
        lookAgain(at: move)
        return true
    }

    /// Moves the window and returns the frame it took.
    private func put(_ move: Move) throws -> CGRect? {
        let window = move.window, target = move.target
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

    private func value<T>(_ element: AXUIElement, _ attribute: String) throws -> T? {
        var result: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
        if error == .cannotComplete { throw NotAnswering() }
        return error == .success ? result as? T : nil
    }

    private func isSettable(_ element: AXUIElement, _ attribute: String) throws -> Bool {
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, attribute as CFString, &settable) == .cannotComplete { throw NotAnswering() }
        return settable.boolValue
    }

    private func frame(of window: AXUIElement) throws -> CGRect? {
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
