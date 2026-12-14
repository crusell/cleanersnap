import AppKit
import SnapCore

/// Hidden flags that measure the real app, print one JSON line and exit.
///   --check-access
///   --bench-launch
///   --bench-idle <seconds> [--open-settings]
///   --bench-handler
///   --bench-preview
///   --bench-tile [--fixture <path to SnapFixture>]
///   --bench-snap [--min WxH] [--fixed] [--enhanced] [--hang] [--fixture <path to SnapFixture>]
enum Bench {
    private static let arguments = CommandLine.arguments

    /// The welcome guide stays closed then.
    static let isRunning = arguments.contains { $0.hasPrefix("--") }
    static let opensSettings = arguments.contains("--open-settings")

    static func checkAccess() {
        if arguments.contains("--check-access") { finish(["trusted": AXIsProcessTrusted()]) }
    }

    /// Called at the end of launching.
    static func launched(trusted: Bool) {
        if arguments.contains("--bench-launch") {
            finish(["bench": "launch", "ms": Date.now.timeIntervalSince(processStart()) * 1000, "trusted": trusted])
        } else if let seconds = argument(after: "--bench-idle").flatMap(Double.init) {
            Task { await idle(seconds: seconds, trusted: trusted) }
        } else if arguments.contains("--bench-handler") {
            handler()
        } else if arguments.contains("--bench-preview") {
            Task { await preview() }
        } else if arguments.contains("--bench-tile") {
            guard trusted else { finish(["bench": "tile", "trusted": false, "skipped": true]) }
            Task { await tile() }
        } else if arguments.contains("--bench-snap") {
            guard trusted else { finish(["bench": "snap", "trusted": false, "skipped": true]) }
            Task { await snap() }
        }
    }

    private static func argument(after flag: String) -> String? {
        guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    private static func finish(_ result: [String: Any], ok: Bool = true) -> Never {
        let data = try! JSONSerialization.data(withJSONObject: result, options: .sortedKeys)
        print(String(decoding: data, as: UTF8.self))
        exit(ok ? 0 : 1)
    }

    // MARK: Launch and idle

    private static func processStart() -> Date {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&name, 4, &info, &size, nil, 0)
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1e6)
    }

    private static func usage() -> rusage_info_v4 {
        var info = rusage_info_v4()
        withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { _ = proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return info
    }

    private static func idle(seconds: Double, trusted: Bool) async {
        try? await Task.sleep(for: .seconds(5))  // let launching settle
        let a = usage()
        try? await Task.sleep(for: .seconds(seconds))
        let b = usage()
        var timebase = mach_timebase_info()
        mach_timebase_info(&timebase)
        let ticks = Double(b.ri_user_time + b.ri_system_time - a.ri_user_time - a.ri_system_time)
        let cpu = ticks * Double(timebase.numer) / Double(timebase.denom) / 1e9
        finish(["bench": "idle", "seconds": seconds, "trusted": trusted, "cpu_percent": cpu / seconds * 100,
                "wakeups": b.ri_pkg_idle_wkups + b.ri_interrupt_wkups - a.ri_pkg_idle_wkups - a.ri_interrupt_wkups,
                "footprint_mb": Double(a.ri_phys_footprint) / 1_048_576])
    }

    // MARK: Dragging

    /// A million events through the event tap's handler. No tap is created, and the answers are made up.
    private static func handler() {
        let tap = EventTap(mover: WindowMover())
        let display = Display(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                              visible: CGRect(x: 0, y: 33, width: 1512, height: 879))
        let window = DragWindow(id: 1, pid: 1, frame: CGRect(x: 400, y: 300, width: 600, height: 400), isSnapped: false)
        var previews = 0, commits = 0
        tap.perform = { effect in
            switch effect {
            case .find(_, let gesture): tap.found(window, displays: [display], gesture: gesture)
            case .look(_, let gesture): tap.looked(window.frame.offsetBy(dx: 50, dy: 0), displays: [display], gesture: gesture)
            case .showPreview: previews += 1
            case .commit: commits += 1
            default: break
            }
        }
        // From the title bar to the left edge, up along it and into the corner.
        let path = (0..<98).map { CGPoint(x: max(0, 700 - 10 * Double($0)), y: $0 < 70 ? 310 : 310 - 10 * Double($0 - 69)) }
        let events = ([(.leftMouseDown, path[0])] + path.map { (.leftMouseDragged, $0) } + [(.leftMouseUp, path[97])])
            .map { (type: CGEventType, point: CGPoint) in
                (type, CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)!)
            }
        var times: [UInt64] = []
        times.reserveCapacity(1_000_000)
        for _ in 1...10_000 {
            for (type, event) in events {
                // Time on the CPU, as the Mac may be busy with something else.
                let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                tap.handle(type, event)
                times.append(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
            }
        }
        times.sort()
        let p99 = Double(times[times.count * 99 / 100]) / 1000, most = Double(times.last!) / 1000
        finish(["bench": "handler", "events": times.count, "median_us": Double(times[times.count / 2]) / 1000, "p99_us": p99,
                "max_us": most, "previews": previews, "commits": commits],
               ok: p99 < 20 && most < 200 && commits == 10_000 && previews == 20_000)
    }

    /// Shows, moves and hides the real preview 200 times. Each time runs until Core Animation has the change.
    private static func preview() async {
        guard let display = Displays.current().first else { finish(["bench": "preview", "error": "no display"], ok: false) }
        func time(_ body: () -> Void) -> Double {
            let start = ContinuousClock.now
            body()
            CATransaction.flush()
            return (ContinuousClock.now - start) / .milliseconds(1)
        }
        func zone(_ action: SnapAction) -> Zone { Zone(action: action, display: display, needsDwell: false) }
        var panel: PreviewPanel!
        let first = time {
            panel = PreviewPanel()
            panel.show(zone(.leftHalf))
        }
        panel.hide()
        var times: [Double] = []
        for _ in 1...200 {
            try? await Task.sleep(for: .milliseconds(15))
            times.append(time { panel.show(zone(.leftHalf)) })
            try? await Task.sleep(for: .milliseconds(15))
            times.append(time { panel.show(zone(.topLeft)) })
            try? await Task.sleep(for: .milliseconds(15))
            times.append(time { panel.hide() })
        }
        times.sort()
        let p95 = times[times.count * 95 / 100]
        finish(["bench": "preview", "first_ms": first, "median_ms": times[times.count / 2], "p95_ms": p95, "max_ms": times.last!],
               ok: p95 < 8 && first < 8)
    }

    // MARK: Tiling

    /// Tiles the main display for SnapFixture's windows only, and checks after every change that they fill it.
    private static func tile() async {
        let fixture = Process(), commands = Pipe()
        fixture.executableURL = fixtureURL
        fixture.arguments = ["--commands"]
        fixture.standardInput = commands
        do { try fixture.run() } catch { finish(["bench": "tile", "error": "\(error)"], ok: false) }
        let pid = fixture.processIdentifier
        try? await Task.sleep(for: .seconds(2))
        guard let display = Displays.current().first else { finish(["bench": "tile", "error": "no display"], ok: false) }
        let mover = WindowMover(), tiler = Tiler(mover: mover, only: pid)
        tiler.set([Tiler.uuid(display.id)])
        try? await Task.sleep(for: .milliseconds(500))

        func windows() -> [ScreenWindow] { WindowProbe.onScreen().filter { $0.pid == pid } }
        func fill(_ frames: [CGRect], _ windows: [ScreenWindow]) -> Bool {
            frames.count == windows.count && frames.allSatisfy { frame in windows.contains { $0.frame.isClose(to: frame) } }
        }
        var times: [Double] = [], failures: [String] = [], checks = 0
        /// `expected` tiles once the windows on screen have changed, and nothing moving a second later.
        func check(_ name: String, _ expected: [CGRect], _ change: () -> Void) async {
            checks += 1
            let before = Set(windows().map(\.id)), start = ContinuousClock.now
            var changed = start, done: ContinuousClock.Instant?
            change()
            while done == nil, .now - start < .seconds(3) {
                try? await Task.sleep(for: .milliseconds(2))
                let now = windows()
                if changed == start, Set(now.map(\.id)) != before { changed = .now }
                if fill(expected, now) { done = .now }
            }
            try? await Task.sleep(for: .seconds(1))
            if let done, fill(expected, windows()) {
                if changed != start { times.append(max(0, (done - changed) / .milliseconds(1))) }
            } else {
                failures.append("\(name): \(windows().map(\.frame)), wanted \(expected)")
            }
        }
        func send(_ command: String) -> () -> Void { { commands.fileHandleForWriting.write(Data((command + "\n").utf8)) } }
        func act(_ action: SnapAction) -> () -> Void {
            { mover.perform(action, pid: pid, displays: [display]) { _ in DispatchQueue.main.async { tiler.poke(after: 0) } } }
        }
        func tiles(_ count: Int, _ ratio: CGFloat? = nil) -> [CGRect] { Tiling.frames(count: count, on: display, ratio: ratio) }

        for round in 1...5 {
            for (command, count) in [("open", 1), ("open", 2), ("open", 3), ("open", 4), ("mini", 3), ("demini", 4), ("hide", 0), ("unhide", 4),
                                     ("tab", 4), ("switch", 4), ("switch", 4), ("close", 4), ("close", 3), ("close", 2)] {
                await check("\(round) \(command)", tiles(count), send(command))
            }
            if round == 5 {
                // Windows on the desktop must not move while one is in full screen.
                send("full")()
                try? await Task.sleep(for: .seconds(3))
                await check("back from full screen", tiles(2), send("full"))
                // The last window opened has the focus and is the second tile.
                // Only the app in front has a focused window for sure.
                NSRunningApplication(processIdentifier: pid)?.activate()
                let half = tiles(2)
                await check("wider", tiles(2, 0.55), act(.rightHalf))
                await check("narrower", half, act(.leftHalf))
                await check("fill", [half[0], tiles(1)[0]], act(.maximise))
                await check("restore", half, act(.restore))
                await check("main", half, act(.makeMain))
                if let front = windows().first, !front.frame.isClose(to: half[0]) { failures.append("main: at \(front.frame)") }
                await check("fill as main", [tiles(1)[0], half[1]], act(.maximise))
                await check("restore as main", half, act(.restore))
                act(.float)()
                try? await Task.sleep(for: .seconds(1))
                if !windows().contains(where: { $0.frame.isClose(to: tiles(1)[0]) }) { failures.append("float: \(windows().map(\.frame))") }
                await check("tile again", half, act(.float))
                // A new window of an app that floats is left where it opens.
                tiler.floatingApps = ["only"]
                send("open")()
                try? await Task.sleep(for: .seconds(1))
                if windows().count != 3 || !half.allSatisfy({ frame in windows().contains { $0.frame.isClose(to: frame) } }) {
                    failures.append("floats when new: \(windows().map(\.frame))")
                }
                tiler.floatingApps = []
                await check("floating closed", half, send("close"))
                // Nor is a window that cannot be zoomed.
                send("panel")()
                try? await Task.sleep(for: .seconds(1))
                if windows().count != 3 || !half.allSatisfy({ frame in windows().contains { $0.frame.isClose(to: frame) } }) {
                    failures.append("panel: \(windows().map(\.frame))")
                }
                await check("panel closed", half, send("close"))
            }
            await check("\(round) last but one", tiles(1), send("close"))
            await check("\(round) last", [], send("close"))
        }
        // Windows that need more than their share, with and without enough room for all.
        let big = CGSize(width: 938, height: 684)
        func tiles(least: [CGSize]) -> [CGRect] { Tiling.frames(count: least.count, on: display, least: least) }
        await check("one before big", tiles(1), send("open"))
        await check("big", tiles(least: [.zero, big]), send("big"))
        await check("two big", tiles(least: [.zero, big, big]), send("big"))
        for (left, name) in [(tiles(least: [.zero, big]), "one big left"), (tiles(1), "none left"), ([], "no window")] { await check(name, left, send("close")) }
        // Two halves of the screen as two displays, the right one tiled and the app kept on it.
        tiler.set([])
        let v = display.visible
        let halves = [0, 1].map { i in
            let x = v.minX + v.width / 2 * CGFloat(i)
            return Display(id: 900_001 + CGDirectDisplayID(i), frame: CGRect(x: x, y: display.frame.minY, width: v.width / 2, height: display.frame.height),
                           visible: CGRect(x: x, y: v.minY, width: v.width / 2, height: v.height))
        }
        let right = Tiler.uuid(halves[1].id)
        tiler.connected = { halves }
        tiler.keptApps = ["only": right]
        tiler.set([right])
        try? await Task.sleep(for: .milliseconds(500))
        await check("kept 1", Tiling.frames(count: 1, on: halves[1]), send("open"))
        await check("kept 2", Tiling.frames(count: 2, on: halves[1]), send("open"))
        tiler.keptApps = [:]
        send("open")()
        try? await Task.sleep(for: .seconds(1))
        if !windows().contains(where: { halves[0].frame.contains($0.frame) }) { failures.append("not kept: \(windows().map(\.frame))") }
        kill(pid, SIGKILL)
        times.sort()
        let median = times.isEmpty ? 0 : times[times.count / 2], p95 = times.isEmpty ? 0 : times[times.count * 95 / 100]
        finish(["bench": "tile", "trusted": true, "checks": checks, "median_ms": median, "p95_ms": p95, "max_ms": times.last ?? 0,
                "failed": failures.count, "failures": Array(failures.prefix(8))], ok: failures.isEmpty)
    }

    // MARK: Snapping

    private static var fixtureURL: URL {
        argument(after: "--fixture").map { URL(filePath: $0) }
            ?? Bundle.main.executableURL!.deletingLastPathComponent().appending(path: "SnapFixture")
    }

    /// Starts SnapFixture and moves its window only, checking the result with WindowServer.
    private static func snap() async {
        let fixture = Process()
        fixture.executableURL = fixtureURL
        fixture.arguments = Array(arguments.dropFirst())
        do { try fixture.run() } catch { finish(["bench": "snap", "error": "\(error)"], ok: false) }
        let pid = fixture.processIdentifier
        func end(_ result: [String: Any], ok: Bool) -> Never {
            kill(pid, SIGKILL)  // a hung fixture ignores anything softer
            finish(result.merging(["bench": "snap", "trusted": true, "ok": ok]) { $1 }, ok: ok)
        }
        for _ in 1...50 where bounds(pid: pid) == nil { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(1))
        guard bounds(pid: pid) != nil else { end(["error": "no fixture window"], ok: false) }

        let mover = WindowMover()
        if arguments.contains("--hang") {
            let stall = Stall()
            let (outcome, ms) = await perform(.leftHalf, pid: pid, with: mover)
            let longest = stall.stop()
            end(["outcome": outcome.rawValue, "abandoned_ms": ms, "main_stall_ms": longest],
                ok: outcome == .cannotMove && ms < 500 && longest < 5)
        }

        let displays = Displays.current()
        let least = argument(after: "--min")?.split(separator: "x").compactMap { Double($0) } ?? [0, 0]
        // The extra halves go through the whole cycle, which starts over after Centre.
        let actions = ([.leftHalf, .centre, .leftHalf, .leftHalf, .leftHalf] + SnapAction.allCases)
            .filter { ($0 != .nextDisplay || displays.count > 1) && !$0.isBeta }
        var times: [Double] = []
        var failures: [String] = []
        for _ in 1...20 {
            var snappedTo: CGRect?, earlier: CGRect?
            for action in actions {
                let before = bounds(pid: pid) ?? .zero
                let (outcome, ms) = await perform(action, pid: pid, with: mover)
                times.append(ms)
                try? await Task.sleep(for: .milliseconds(150))  // past the mover's second look
                let after = bounds(pid: pid) ?? .zero
                guard let (target, display) = Targets.destination(for: action, frame: before, snappedTo: snappedTo,
                                                                  earlier: earlier, displays: displays) else { continue }
                let size = arguments.contains("--fixed") ? before.size
                    : CGSize(width: max(target.width, least[0]), height: max(target.height, least[1]))
                let wanted = Placement.resolve(actual: size, target: target, display: display)
                if outcome != .moved || !after.isClose(to: wanted, tolerance: 1)
                    || !display.visible.contains(after) {
                    failures.append("\(action) \(outcome): \(before) to \(after), wanted \(wanted)")
                }
                let snaps = Targets.rect(for: action, on: display) != nil
                if snaps, snappedTo == nil { earlier = before }
                snappedTo = snaps ? target : nil
            }
        }
        if arguments.contains("--enhanced") {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), "AXEnhancedUserInterface" as CFString, &value)
            if value as? Bool != true { failures.append("AXEnhancedUserInterface was not put back") }
        }
        times.sort()
        end(["moves": times.count, "median_ms": times[times.count / 2], "p95_ms": times[times.count * 95 / 100],
             "failed": failures.count, "failures": Array(failures.prefix(5))], ok: failures.isEmpty)
    }

    /// Milliseconds from asking to the mover's last call to the app returning.
    private static func perform(_ action: SnapAction, pid: pid_t, with mover: WindowMover) async -> (WindowMover.Outcome, Double) {
        let start = ContinuousClock.now
        return await withCheckedContinuation { continuation in
            mover.perform(action, pid: pid, displays: Displays.current()) { outcome in
                continuation.resume(returning: (outcome, (ContinuousClock.now - start) / .milliseconds(1)))
            }
        }
    }

    private static func bounds(pid: pid_t) -> CGRect? { WindowProbe.onScreen().first { $0.pid == pid }?.frame }
}

/// Measures the longest time the main thread takes to answer.
private nonisolated final class Stall: @unchecked Sendable {
    private let lock = NSLock()
    private var longest = 0.0
    private var stopped = false

    init() {
        Thread.detachNewThread { [self] in
            while lock.withLock({ !stopped }) {
                let start = ContinuousClock.now
                DispatchQueue.main.sync {}
                let ms = (ContinuousClock.now - start) / .milliseconds(1)
                lock.withLock { longest = max(longest, ms) }
                usleep(1000)
            }
        }
    }

    func stop() -> Double {
        lock.withLock {
            stopped = true
            return longest
        }
    }
}
