import CoreGraphics

public enum Tiling {
    /// How much of the display the main window may get.
    public static let ratios: ClosedRange<CGFloat> = 0.25...0.75

    /// Where `count` windows go on a display, the main one first. They fill the visible frame without gaps.
    /// Standing: rows. Wide: the main window beside rows. At least twice as wide as high: up to three columns.
    public static func frames(count: Int, on display: Display, ratio: CGFloat? = nil) -> [CGRect] {
        let v = display.visible
        guard count > 1 else { return count == 1 ? [cut(v, 0...1, 0...1)] : [] }
        let main = ratio ?? share(count: count, on: display)
        if display.isStanding {
            return [cut(v, 0...1, 0...main)] + parts(count - 1, from: main).map { cut(v, 0...1, $0) }
        }
        let columns = columns(count: count, on: display)
        var result = [cut(v, 0...main, 0...1)]
        var left = count - 1
        for (i, column) in parts(columns, from: main).enumerated() {
            // The last column takes the odd window.
            let rows = left / (columns - i)
            left -= rows
            result += parts(rows, from: 0).map { cut(v, column, $0) }
        }
        return result
    }

    /// The main window's part of the display if the user has not changed it.
    static func share(count: Int, on display: Display) -> CGFloat {
        display.isStanding ? max(1 / CGFloat(count), 1 / 3) : 1 / CGFloat(columns(count: count, on: display) + 1)
    }

    /// Columns beside the main window.
    private static func columns(count: Int, on display: Display) -> Int {
        display.frame.width >= 2 * display.frame.height ? min(count - 1, 2) : 1
    }

    /// `start` to 1 in equal parts.
    private static func parts(_ count: Int, from start: CGFloat) -> [ClosedRange<CGFloat>] {
        let size = (1 - start) / CGFloat(count)
        return (0..<count).map { start + size * CGFloat($0)...($0 == count - 1 ? 1 : start + size * CGFloat($0 + 1)) }
    }

    private static func cut(_ r: CGRect, _ x: ClosedRange<CGFloat>, _ y: ClosedRange<CGFloat>) -> CGRect {
        CGRect(left: r.minX + r.width * x.lowerBound, top: r.minY + r.height * y.lowerBound,
               right: r.minX + r.width * x.upperBound, bottom: r.minY + r.height * y.upperBound)
    }
}

/// A window on screen, as WindowServer lists it.
public struct ScreenWindow: Equatable, Sendable {
    public var id: CGWindowID
    public var pid: pid_t
    public var frame: CGRect

    public init(id: CGWindowID, pid: pid_t, frame: CGRect) {
        self.id = id
        self.pid = pid
        self.frame = frame
    }
}

/// The order of the windows on one tiled display. Windows that are not on screen keep their place,
/// so every Space has its own layout and a window comes back to where it was.
public struct TileOrder: Equatable, Sendable {
    public private(set) var ids: [CGWindowID] = []
    /// They fill the display, one on each Space at most.
    public private(set) var filling: Set<CGWindowID> = []
    /// The main window's part of the display; nil is the layout's own.
    public private(set) var ratio: CGFloat?

    public init() {}

    /// Where each of the windows on screen goes. New ones join at the end, in the order given.
    public mutating func layout(_ windows: [CGWindowID], on display: Display) -> [(id: CGWindowID, frame: CGRect)] {
        ids += windows.filter { !ids.contains($0) }
        let shown = ids.filter(windows.contains)
        let frames = Tiling.frames(count: shown.count, on: display, ratio: ratio)
        return zip(shown, frames).map { ($0, filling.contains($0) ? Tiling.frames(count: 1, on: display)[0] : $1) }
    }

    /// `new` is another tab of the window that `old` was, so it takes over its place.
    /// False if nothing was done.
    public mutating func replace(_ old: CGWindowID, with new: CGWindowID, evenIfPlaced: Bool) -> Bool {
        guard old != new, ids.contains(old), evenIfPlaced || !ids.contains(new) else { return false }
        ids.removeAll { $0 == new }
        ids[ids.firstIndex(of: old)!] = new
        if filling.remove(old) != nil { filling.insert(new) }
        return true
    }

    public mutating func remove(_ id: CGWindowID) {
        ids.removeAll { $0 == id }
        filling.remove(id)
    }

    /// The main window on this Space is the first one that is on screen, so `id` goes before all of them.
    public mutating func makeMain(_ id: CGWindowID, among shown: [CGWindowID]) {
        guard ids.contains(id) else { return }
        filling.subtract(shown)
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
    }

    public mutating func swap(_ a: CGWindowID, _ b: CGWindowID) {
        guard let i = ids.firstIndex(of: a), let j = ids.firstIndex(of: b) else { return }
        ids.swapAt(i, j)
    }

    public mutating func fill(_ id: CGWindowID, among shown: [CGWindowID]) {
        filling.subtract(shown)
        filling.insert(id)
    }

    public mutating func restore(_ id: CGWindowID) { filling.remove(id) }

    /// Makes the main window's part larger or smaller while `count` windows are on screen.
    public mutating func resize(by step: CGFloat, count: Int, on display: Display) {
        let current = ratio ?? Tiling.share(count: max(count, 2), on: display)
        ratio = min(max(current + step, Tiling.ratios.lowerBound), Tiling.ratios.upperBound)
    }
}
