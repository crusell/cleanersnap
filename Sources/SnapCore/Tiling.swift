import CoreGraphics

public enum Tiling {
    /// How much of the display the main window may get.
    public static let ratios: ClosedRange<CGFloat> = 0.25...0.75

    /// Where `count` windows go on a display, the main one first. They fill the visible frame without gaps.
    /// The first ones get a full lane each: a column, or a row on a standing display. The main one keeps its lane;
    /// more windows share the others in turn, so a new window never sends another one to a different lane.
    /// `least` is how small each window can get, as far as that is known. A window that needs more than its share gets it
    /// from its neighbours. If there is not enough for all, they overlap.
    public static func frames(count: Int, on display: Display, ratio: CGFloat? = nil, least: [CGSize] = []) -> [CGRect] {
        let v = display.visible, isStanding = display.isStanding
        guard count > 0 else { return [] }
        func need(_ i: Int, across: Bool) -> CGFloat {
            guard i < least.count else { return 0 }
            return across != isStanding ? least[i].width : least[i].height
        }
        let lanes = lanes(count: count, on: display)
        let main = lanes == 1 ? 1 : ratio ?? share(count: count, on: display)
        // The main window has the first lane, the others share the rest in turn.
        let members = [[0]] + (1..<lanes).map { Array(stride(from: $0, to: count, by: lanes - 1)) }
        let shares = [main] + Array(repeating: (1 - main) / CGFloat(max(lanes - 1, 1)), count: lanes - 1)
        let across = split(isStanding ? v.height : v.width, shares, members.map { $0.map { need($0, across: true) }.max() ?? 0 })
        var result = Array(repeating: CGRect.zero, count: count)
        for (lane, windows) in zip(across, members) {
            let along = split(isStanding ? v.width : v.height, windows.map { _ in 1 / CGFloat(windows.count) }, windows.map { need($0, across: false) })
            for (i, part) in zip(windows, along) {
                let (x, y) = isStanding ? (part, lane) : (lane, part)
                result[i] = CGRect(left: v.minX + x.lowerBound, top: v.minY + y.lowerBound, right: v.minX + x.upperBound, bottom: v.minY + y.upperBound)
            }
        }
        return result
    }

    /// Divides `length` by the shares, but gives every part at least what it needs.
    private static func split(_ length: CGFloat, _ shares: [CGFloat], _ least: [CGFloat]) -> [ClosedRange<CGFloat>] {
        // So that a window which does not need much is not squeezed to nothing.
        let least = zip(shares, least).map { min(max($1, min($0 * length, 250)), length) }
        if least.reduce(0, +) > length {
            // From the first at the start to the last at the end, as evenly as it goes.
            return least.enumerated().map { i, size in
                let start = (length - size) * CGFloat(i) / CGFloat(least.count - 1)
                return start...start + size
            }
        }
        var sizes = shares.map { $0 * length }
        var fixed: Set<Int> = []
        while let i = sizes.indices.first(where: { !fixed.contains($0) && sizes[$0] < least[$0] - 0.01 }) {
            fixed.insert(i)
            sizes[i] = least[i]
            // What is left goes to the others by their shares.
            let others = sizes.indices.filter { !fixed.contains($0) }
            let left = length - fixed.reduce(0) { $0 + sizes[$1] }, sum = others.reduce(0) { $0 + shares[$1] }
            for j in others { sizes[j] = left * shares[j] / sum }
        }
        var edge: CGFloat = 0
        return sizes.enumerated().map { i, size in
            let start = edge
            edge = i == sizes.count - 1 ? length : edge + size
            return start...max(start, edge)
        }
    }

    /// The main window's part of the display if the user has not changed it.
    static func share(count: Int, on display: Display) -> CGFloat { 1 / CGFloat(lanes(count: count, on: display)) }

    /// Three columns need a large display. Rows can be lower than columns are narrow.
    private static func lanes(count: Int, on display: Display) -> Int {
        min(count, display.isStanding || display.frame.width >= 2200 ? 3 : 2)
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
    public mutating func layout(_ windows: [CGWindowID], on display: Display, least: [CGWindowID: CGSize] = [:]) -> [(id: CGWindowID, frame: CGRect)] {
        ids += windows.filter { !ids.contains($0) }
        let shown = ids.filter(windows.contains)
        let frames = Tiling.frames(count: shown.count, on: display, ratio: ratio, least: shown.map { least[$0] ?? .zero })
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
