import AppKit
import SnapCore

/// Listens to the left mouse button and snaps dragged windows. Receives nothing while no button is held.
final class EventTap {
    /// Called after a snap and when macOS disabled the tap: good moments to check that access is still there.
    var recheck: () -> Void = {}
    /// Carries out what the tracker decides. The benchmark replaces it.
    var perform: (DragTracker.Effect) -> Void = { _ in }

    /// Called when the button is released after a drag of any kind.
    var dropped: (CGPoint) -> Void = { _ in }

    private var tracker = DragTracker()
    private var pressed = CGPoint.zero
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private lazy var preview = PreviewPanel()
    private let probes = DispatchQueue(label: "probe", qos: .userInteractive)

    init(mover: WindowMover) {
        perform = { [unowned self] in live($0, mover) }
    }

    /// Creates the tap if it is missing and wakes it if macOS disabled it. Needs Accessibility access.
    /// False if macOS refuses, which a relaunch may cure.
    @discardableResult
    func start() -> Bool {
        if let port {
            if CGEvent.tapIsEnabled(tap: port) { return true }
            reset()
            CGEvent.tapEnable(tap: port, enable: true)
            if CGEvent.tapIsEnabled(tap: port) { return true }
            // Dead, as after access was revoked and granted again unnoticed.
            stop()
        }
        let mask = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp].reduce(0) { $0 | CGEventMask(1) << $1.rawValue }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                           eventsOfInterest: mask, callback: tapped,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    func stop() {
        reset()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
    }

    func set(paused: Bool, tiling: SystemTiling, tiled: Set<CGDirectDisplayID>) {
        tracker.tiled = tiled
        tracker.leavesOptionToSystem = tiling.usesOption
        tracker.leavesTopToSystem = tiling.takesTopEdge
        guard paused != tracker.isPaused else { return }
        tracker.isPaused = paused
        reset()
    }

    /// Ends the current drag, so a preview can never be left behind.
    func reset() { apply(tracker.reset()) }

    /// Shows for a moment which display something was done to.
    func flash(_ display: Display) {
        reset()
        let zone = Zone(action: .maximise, display: display, needsDwell: false)
        preview.show(zone)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.preview.hide(zone) }
    }

    /// Runs for every event, so it only does arithmetic. Questions to WindowServer and apps go to other queues.
    func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .leftMouseDown:
            pressed = event.location
            apply(tracker.down(pressed))
        case .leftMouseDragged: apply(tracker.dragged(event.location, option: event.flags.contains(.maskAlternate)))
        case .leftMouseUp:
            let point = event.location
            apply(tracker.up(point, option: event.flags.contains(.maskAlternate)))
            if hypot(point.x - pressed.x, point.y - pressed.y) > 4 { dropped(point) }
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            reset()
            DispatchQueue.main.async { self.recheck() }
        default: break
        }
    }

    func found(_ window: DragWindow?, displays: [Display], gesture: Int) {
        apply(tracker.found(window, displays: displays, gesture: gesture))
    }

    func looked(_ frame: CGRect?, displays: [Display], gesture: Int) {
        apply(tracker.looked(frame, displays: displays, gesture: gesture))
    }

    private func apply(_ effects: [DragTracker.Effect]) {
        for effect in effects { perform(effect) }
    }

    private func live(_ effect: DragTracker.Effect, _ mover: WindowMover) {
        switch effect {
        case .find(let point, let gesture):
            probes.async {
                let window = WindowProbe.window(at: point).map {
                    DragWindow(id: $0.id, pid: $0.pid, frame: $0.frame, isSnapped: mover.isSnapped(pid: $0.pid, at: $0.frame))
                }
                DispatchQueue.main.async { self.found(window, displays: Displays.current(), gesture: gesture) }
            }
        case .look(let id, let gesture):
            probes.async {
                let frame = WindowProbe.frame(of: id)
                DispatchQueue.main.async { self.looked(frame, displays: Displays.current(), gesture: gesture) }
            }
        case .rest(let gesture):
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { self.apply(self.tracker.rested(gesture: gesture)) }
        case .dwell(let id):
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.apply(self.tracker.dwelt(id)) }
        case .showPreview(let zone): preview.show(zone)
        case .hidePreview: preview.hide()
        case .restoreSize(let window, let x, let limit): mover.restoreSize(of: window, grabbedAt: x, limit: limit)
        case .commit(let zone, let window):
            mover.drop(window, into: zone)
            DispatchQueue.main.async { self.recheck() }
        }
    }
}

private nonisolated func tapped(_: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent, _ tap: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    // The tap's source is on the main run loop.
    nonisolated(unsafe) let event = event
    nonisolated(unsafe) let tap = tap
    MainActor.assumeIsolated {
        if let tap { Unmanaged<EventTap>.fromOpaque(tap).takeUnretainedValue().handle(type, event) }
    }
    return Unmanaged.passUnretained(event)
}
