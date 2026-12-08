import CoreGraphics

/// The window under the pointer when the mouse button went down.
public struct DragWindow: Equatable, Sendable {
    public var id: CGWindowID
    public var pid: pid_t
    public var frame: CGRect
    /// It was where CleanerSnap had put it, so dragging it away gives it its earlier size back.
    public var isSnapped: Bool

    public init(id: CGWindowID, pid: pid_t, frame: CGRect, isSnapped: Bool) {
        self.id = id
        self.pid = pid
        self.frame = frame
        self.isSnapped = isSnapped
    }
}

/// Decides from mouse events and looks at one window whether a window is being dragged, and what to do about it.
/// It has no clock and asks nobody: the caller carries out the effects and reports back.
public struct DragTracker {
    public enum Effect: Equatable, Sendable {
        /// Find the window at the point, then call `found`.
        case find(CGPoint, gesture: Int)
        /// Read the window's frame, then call `looked`.
        case look(CGWindowID, gesture: Int)
        /// Call `rested` after 30 ms.
        case rest(gesture: Int)
        /// Call `dwelt` after 150 ms.
        case dwell(Int)
        case showPreview(Zone)
        case hidePreview
        /// The pointer holds the window `grabbedAt` points from its left edge. It may have come from a larger display,
        /// so it gets no larger than `limit`.
        case restoreSize(DragWindow, grabbedAt: CGFloat, limit: CGSize)
        case commit(Zone, DragWindow)
    }

    private enum Probe { case ready, looking, resting }

    private struct Gesture {
        let start: CGPoint
        var point: CGPoint
        var hasMoved = false
        var isReleased = false

        var window: DragWindow?
        var displays: [Display] = []
        /// The window follows the pointer. Never questioned again, so the resize that
        /// `restoreSize` causes is not mistaken for one by the user.
        var isConfirmed = false

        var probe = Probe.ready
        var looks = 0
        /// The mouse did something since the last look that followed a rest.
        var owesLook = false

        var zone: Zone?
        var hasDwelt = false
        var shown: Zone?
    }

    /// macOS tiles on the same drags, or the user turned snapping off. Call `reset` after setting it.
    public var isPaused = false
    /// macOS tiles while Option is held, so such a drag is left to it.
    public var leavesOptionToSystem = false
    /// macOS fills the screen with a window dragged to the menu bar, so nothing snaps there.
    public var leavesTopToSystem = false

    /// Displays where windows are tiled, so nothing snaps at their edges.
    public var tiled: Set<CGDirectDisplayID> = []

    private var gesture: Gesture?
    private var gestures = 0
    private var dwells = 0

    public init() {}

    // MARK: The mouse

    public mutating func down(_ point: CGPoint) -> [Effect] {
        let effects = reset()
        if isPaused { return effects }
        gestures += 1
        gesture = Gesture(start: point, point: point)
        // Asked now and not at the first movement, when a quickly dragged window may already be somewhere else.
        return effects + [.find(point, gesture: gestures)]
    }

    public mutating func dragged(_ point: CGPoint, option: Bool = false) -> [Effect] {
        moved(point, option: option, released: false)
    }

    /// If it is not clear yet whether a window was dragged, the gesture stays open until the next answers.
    public mutating func up(_ point: CGPoint, option: Bool = false) -> [Effect] {
        moved(point, option: option, released: true)
    }

    /// Forgets the gesture. Nothing more happens until the next `down`.
    public mutating func reset() -> [Effect] {
        defer { gesture = nil }
        return gesture?.shown == nil ? [] : [.hidePreview]
    }

    private mutating func moved(_ point: CGPoint, option: Bool, released: Bool) -> [Effect] {
        guard var g = gesture, !g.isReleased else { return [] }
        if option && leavesOptionToSystem { return reset() }
        g.point = point
        g.hasMoved = g.hasMoved || hypot(point.x - g.start.x, point.y - g.start.y) > 4
        g.isReleased = released
        g.owesLook = true
        gesture = g
        if !g.hasMoved { return released ? reset() : [] }
        return update(mayLook: true)
    }

    // MARK: Answers

    public mutating func found(_ window: DragWindow?, displays: [Display], gesture id: Int) -> [Effect] {
        guard id == gestures, gesture != nil else { return [] }
        guard let window else { return reset() }
        gesture?.window = window
        gesture?.displays = displays
        return update(mayLook: true)
    }

    /// `frame` is nil if the window is gone.
    public mutating func looked(_ frame: CGRect?, displays: [Display], gesture id: Int) -> [Effect] {
        guard id == gestures, var g = gesture, let window = g.window, g.probe == .looking else { return [] }
        // Another size means the user is resizing it.
        guard let frame, abs(frame.width - window.frame.width) < 1, abs(frame.height - window.frame.height) < 1 else { return reset() }
        g.displays = displays
        // It need not follow the pointer exactly: macOS stops it below the menu bar, and it lags behind a quick drag.
        guard hypot(frame.minX - window.frame.minX, frame.minY - window.frame.minY) > 2 else {
            g.probe = .resting
            gesture = g
            return [.rest(gesture: id)]
        }
        g.probe = .ready
        g.isConfirmed = true
        gesture = g
        return update(mayLook: false)
    }

    public mutating func rested(gesture id: Int) -> [Effect] {
        guard id == gestures, var g = gesture, g.probe == .resting else { return [] }
        // One look follows the last mouse event, then it takes another event: text can be selected for minutes.
        let due = g.owesLook
        g.owesLook = false
        g.probe = .ready
        gesture = g
        return update(mayLook: due)
    }

    public mutating func dwelt(_ id: Int) -> [Effect] {
        guard id == dwells, let g = gesture, g.zone != nil, !g.isReleased else { return [] }
        gesture?.hasDwelt = true
        return update(mayLook: false)
    }

    // MARK: Deciding

    private mutating func update(mayLook: Bool) -> [Effect] {
        guard var g = gesture, g.hasMoved, let window = g.window else { return [] }
        var effects: [Effect] = []

        var zone = Zones.action(at: g.point, displays: g.displays)
        if let id = zone?.display.id, tiled.contains(id) { zone = nil }
        if leavesTopToSystem, let display = zone?.display,
           g.point.y < max(display.visible.minY, display.frame.minY + Zones.depth) { zone = nil }
        if zone?.action != g.zone?.action || zone?.display.id != g.zone?.display.id || zone?.needsDwell != g.zone?.needsDwell {
            // Once the preview is up it follows the pointer along the display's edges without waiting again.
            g.hasDwelt = zone.map { !$0.needsDwell || $0.display.id == g.shown?.display.id } ?? false
            if zone != nil, !g.hasDwelt, !g.isReleased {
                dwells += 1
                effects.append(.dwell(dwells))
            }
        }
        g.zone = zone
        let active = g.hasDwelt ? zone : nil

        guard g.isConfirmed else {
            // A snapped window is watched outside the zones too, but only at the start: it moves at once if it is dragged.
            let matters = (g.isReleased ? active : zone) != nil || window.isSnapped && g.looks < 10
            if matters, mayLook, g.probe == .ready {
                g.probe = .looking
                g.looks += 1
                effects.append(.look(window.id, gesture: gestures))
            }
            gesture = g
            return g.isReleased && (!matters || g.probe == .ready) ? reset() : effects
        }

        // A window released in a zone goes straight there.
        if window.isSnapped, !g.isReleased || active == nil,
           let i = g.displays.index(holding: CGRect(origin: g.point, size: .zero)) {
            effects.append(.restoreSize(window, grabbedAt: g.start.x - window.frame.minX, limit: g.displays[i].visible.size))
            g.window?.isSnapped = false
        }
        if g.isReleased {
            gesture = g
            effects += reset()
            if let active { effects.append(.commit(active, window)) }
            return effects
        }
        if active != g.shown {
            effects.append(active.map { .showPreview($0) } ?? .hidePreview)
            g.shown = active
        }
        gesture = g
        return effects
    }
}
