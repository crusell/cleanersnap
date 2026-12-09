import AppKit
import ColorSync
import SnapCore

/// Keeps the windows on tiled displays arranged. While no display is tiled it observes nothing and costs nothing.
/// Whatever happens only asks for a pass; the mover does the work on its own queue.
final class Tiler {
    private let mover: WindowMover
    /// The apps whose windows are tiled, with their bundle identifiers. The benchmark tiles only its own.
    private var apps: [pid_t: String] = [:]
    private let only: pid_t?
    /// The benchmark pretends that there are two.
    var connected: @MainActor () -> [Display] = Displays.current
    /// Bundle identifiers of apps whose new windows go to one display, and its UUID.
    var keptApps: [String: String] = [:]
    /// Bundle identifiers of apps whose new windows float.
    var floatingApps: Set<String> = []
    private var uuids: Set<String> = []
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    private var next: (due: DispatchTime, pass: DispatchWorkItem)?
    private var released: CGPoint?
    private var changedSpace = ContinuousClock.now - .seconds(9)
    private var closed: [TilePass.Closed] = []
    private var lastLook: DispatchWorkItem?

    init(mover: WindowMover, only: pid_t? = nil) {
        self.mover = mover
        self.only = only
    }

    var isOn: Bool { !uuids.isEmpty }

    /// The tiled displays that are connected.
    var displays: Set<CGDirectDisplayID> { isOn ? tiled(connected()) : [] }

    private func tiled(_ displays: [Display]) -> Set<CGDirectDisplayID> {
        Set(displays.map(\.id).filter { uuids.contains(Self.uuid($0)) })
    }

    /// Display numbers change when a display is connected again. These do not.
    static func uuid(_ display: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return "\(display)" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    func set(_ new: Set<String>) {
        guard new != uuids else { return }
        let wasOn = isOn
        uuids = new
        if isOn != wasOn { if isOn { start() } else { stop() } }
        poke()
    }

    /// Something may have changed on screen.
    func poke(after delay: Double = 0.01) {
        guard isOn else { return }
        pass(after: delay)
        // WindowServer may drop a closed window only when its animation is over.
        lastLook?.cancel()
        let look = DispatchWorkItem { [weak self] in self?.pass(after: 0) }
        lastLook = look
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.35, execute: look)
    }

    func notified(_ name: CFString, _ element: AXUIElement) {
        if name as String == kAXUIElementDestroyedNotification { closed.append(.init(window: element)) }
        poke()
    }

    /// The mouse button was released after a drag.
    func dropped(at point: CGPoint) {
        guard isOn else { return }
        released = point
        poke()
    }

    private func pass(after delay: Double) {
        let due = DispatchTime.now() + delay
        if let next {
            if next.due <= due { return }
            next.pass.cancel()
        }
        let pass = DispatchWorkItem { [weak self] in self?.arrange() }
        next = (due, pass)
        DispatchQueue.main.asyncAfter(deadline: due, execute: pass)
    }

    private func arrange() {
        next = nil
        // Stage Manager may have been turned on since.
        guard isOn, !SystemTiling.isStageManagerOn else { return }
        // Nothing is arranged during a drag, so this is all that is done until it ends.
        if WindowMover.isButtonDown { return pass(after: released == nil ? 0.1 : 0.02) }
        let connected = connected()
        let kept = keptApps.isEmpty ? [:] : apps.compactMapValues { app in
            keptApps[app].flatMap { uuid in connected.first { Self.uuid($0.id) == uuid }?.id }
        }
        let floating = Set(apps.filter { floatingApps.contains($0.value) }.keys)
        let pass = TilePass(displays: connected, tiled: tiled(connected), apps: Set(apps.keys), kept: kept, floating: floating, released: released,
                            changedSpace: .now - changedSpace < .seconds(1), closed: closed)
        released = nil
        closed = []
        mover.arrange(pass) { result in
            DispatchQueue.main.async {
                if !result.isDone {
                    self.released = self.released ?? pass.released
                    self.closed += pass.closed
                }
                if let again = result.again { self.pass(after: again) }
            }
        }
    }

    private func start() {
        mover.startTiling(context: context)
        let workspace = NSWorkspace.shared.notificationCenter
        on(workspace, NSWorkspace.didLaunchApplicationNotification) { $0.observeApps() }
        on(workspace, NSWorkspace.didTerminateApplicationNotification) { $0.observeApps() }
        on(workspace, NSWorkspace.didWakeNotification) { $0.poke(after: 1) }
        on(workspace, NSWorkspace.activeSpaceDidChangeNotification) {
            $0.changedSpace = .now
            $0.poke(after: 0.1)
        }
        // macOS moves windows about itself for a moment.
        on(.default, NSApplication.didChangeScreenParametersNotification) { $0.poke(after: 0.5) }
        on(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) { $0.poke(after: 0.5) }
        observeApps()
    }

    private func stop() {
        for (center, token) in tokens { center.removeObserver(token) }
        tokens = []
        apps = [:]
        released = nil
        lastLook?.cancel()
        mover.stopTiling()
    }

    private func on(_ center: NotificationCenter, _ name: Notification.Name, _ body: @escaping @MainActor (Tiler) -> Void) {
        tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { body(self) } }
        }))
    }

    private var context: UInt { UInt(bitPattern: Unmanaged.passUnretained(self).toOpaque()) }

    private func observeApps() {
        let regular = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
        let running = only.map { [$0: "only"] }
            ?? Dictionary(regular.map { ($0.processIdentifier, $0.bundleIdentifier ?? "") }, uniquingKeysWith: { $1 })
        for pid in running.keys where apps[pid] == nil {
            mover.observe(pid, callback: changed, context: context) {
                DispatchQueue.main.async { self.poke() }
            }
        }
        apps = running
        poke()
    }
}

private nonisolated func changed(_: AXObserver, _ element: AXUIElement, _ name: CFString, _ tiler: UnsafeMutableRawPointer?) {
    // The observers' sources are on the main run loop.
    nonisolated(unsafe) let tiler = tiler, element = element, name = name
    MainActor.assumeIsolated {
        if let tiler { Unmanaged<Tiler>.fromOpaque(tiler).takeUnretainedValue().notified(name, element) }
    }
}
