import CoreGraphics

/// Remembers where snapped windows were before, newest last.
public struct RestoreTable<Window: Equatable> {
    private struct Entry {
        var window: Window
        var pid: pid_t
        var snapped: CGRect
        var earlier: CGRect
    }

    private var entries: [Entry] = []
    private let limit = 50

    public init() {}

    /// Call after moving a window from `current` to `snapped`.
    /// Snapping an already snapped window keeps the frame it had before the first snap.
    public mutating func record(_ window: Window, pid: pid_t, from current: CGRect, to snapped: CGRect) {
        let earlier = earlier(for: window, at: current) ?? current
        remove(window)
        entries.append(Entry(window: window, pid: pid, snapped: snapped, earlier: earlier))
        if entries.count > limit { entries.removeFirst() }
    }

    public func earlier(for window: Window) -> CGRect? {
        entries.first { $0.window == window }?.earlier
    }

    /// The earlier frame, only if the window is still where it was snapped.
    public func earlier(for window: Window, at frame: CGRect) -> CGRect? {
        entries.first { $0.window == window && $0.snapped.isClose(to: frame) }?.earlier
    }

    public func hasEntries(pid: pid_t) -> Bool {
        entries.contains { $0.pid == pid }
    }

    public mutating func remove(_ window: Window) {
        entries.removeAll { $0.window == window }
    }

    public mutating func removeAll(pid: pid_t) {
        entries.removeAll { $0.pid == pid }
    }
}
