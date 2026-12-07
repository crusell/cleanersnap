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
        if Targets.rect(for: action, in: display.visible) != nil || action == .nextDisplay && snappedTo != nil {
            table.record(window, pid: pid, from: current, to: target)
        }
        let resizes = try action != .centre && isSettable(window, kAXSizeAttribute)
        try withoutAnimation(app) {
            if resizes {
                try set(window, position: target.origin)
                try set(window, size: target.size)
                try set(window, position: target.origin)
            } else {
                try set(window, position: Placement.resolve(actual: current.size, target: target, display: display).origin)
            }
        }
        let move = Move(window: window, pid: pid, target: target, display: display)
        try place(move)
        if action == .restore { table.remove(window) }
        lookAgain(at: move)
        return true
    }

    /// Puts a window that took another size than the target's where that size belongs.
    private func place(_ move: Move) throws {
        guard var frame = try frame(of: move.window) else { return }
        let origin = Placement.resolve(actual: frame.size, target: move.target, display: move.display).origin
        if frame.origin != origin {
            try withoutAnimation(AXUIElementCreateApplication(move.pid)) { try set(move.window, position: origin) }
            frame = try self.frame(of: move.window) ?? frame
        }
        table.settle(move.window, at: frame)
    }

    /// Some apps change size a moment after they were asked to.
    private func lookAgain(at move: Move) {
        count += 1
        let id = count
        unsettled[id] = move
        queue.asyncAfter(deadline: .now() + 0.1) {
            self.assumeIsolated { mover in
                guard let move = mover.unsettled.removeValue(forKey: id) else { return }
                _ = mover.answering(move.pid) { try mover.place(move) }
            }
        }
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
