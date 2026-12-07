import CoreGraphics

/// Remembers where snapped windows were before, newest last.
public struct RestoreTable<Window: Equatable> {
    private struct Entry {
        var window: Window
        var pid: pid_t
        /// The frame that was asked for.
        var target: CGRect
        /// The frame the window took, which differs if it has a minimum size, a fixed size or size steps.
        var snapped: CGRect
        var earlier: CGRect
    }

    private var entries: [Entry] = []
    private let limit = 50

    public init() {}

    /// Call after asking a window to go from `current` to `target`, then `settle` if it took another frame.
    /// Snapping an already snapped window keeps the frame it had before the first snap.
    public mutating func record(_ window: Window, pid: pid_t, from current: CGRect, to target: CGRect) {
        let earlier = earlier(for: window, at: current) ?? current
        remove(window)
        entries.append(Entry(window: window, pid: pid, target: target, snapped: target, earlier: earlier))
        if entries.count > limit { entries.removeFirst() }
    }

    /// The window ended up at `frame`. May be called again if it changes size late.
    public mutating func settle(_ window: Window, at frame: CGRect) {
        guard let i = entries.firstIndex(where: { $0.window == window }) else { return }
        entries[i].snapped = frame
    }

    /// What the window was last asked to be, only if it is still where it was snapped.
    /// `Targets.cycle` needs this, not the real frame, for windows that cannot take the exact size.
    public func target(for window: Window, at frame: CGRect) -> CGRect? {
        entries.first { $0.window == window && $0.snapped.isClose(to: frame) }?.target
    }

    public func earlier(for window: Window) -> CGRect? {
        entries.first { $0.window == window }?.earlier
    }

    /// The earlier frame, only if the window is still where it was snapped.
    public func earlier(for window: Window, at frame: CGRect) -> CGRect? {
        entries.first { $0.window == window && $0.snapped.isClose(to: frame) }?.earlier
    }

    /// The app's windows that were snapped to `frame`. More than one if they lie on top of each other.
    public func windows(pid: pid_t, snappedAt frame: CGRect) -> [Window] {
        entries.filter { $0.pid == pid && $0.snapped.isClose(to: frame) }.map(\.window)
    }

    /// Where every remembered window was snapped.
    public var snapped: [(pid: pid_t, frame: CGRect)] {
        entries.map { ($0.pid, $0.snapped) }
    }

    public mutating func remove(_ window: Window) {
        entries.removeAll { $0.window == window }
    }

    public mutating func removeAll(pid: pid_t) {
        entries.removeAll { $0.pid == pid }
    }
}
