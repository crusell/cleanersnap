import CoreGraphics

/// How halves or thirds divide a display: whole percentages that always add up to 100.
public struct Split: Equatable, Sendable {
    public static let halves = Split(unchecked: [50, 50])
    /// Stands for exact thirds.
    public static let thirds = Split(unchecked: [33, 34, 33])
    static let least = 10

    public private(set) var parts: [Int]

    private init(unchecked parts: [Int]) { self.parts = parts }

    /// nil if saved parts are not usable.
    public init?(_ parts: [Int], count: Int) {
        guard parts.count == count, parts.allSatisfy({ (Self.least...100).contains($0) }), parts.reduce(0, +) == 100 else { return nil }
        self.parts = parts
    }

    /// Where the parts meet, from 0 to 1.
    public var dividers: [CGFloat] {
        if self == .thirds { return [1 / 3, 2 / 3] }
        return parts.indices.dropLast().map { CGFloat(parts[...$0].reduce(0, +)) / 100 }
    }

    /// Sets one part and balances the others. The centre third takes from both sides alike, a side takes from the centre first.
    /// So any three sizes can be had by setting the sides.
    public mutating func set(_ i: Int, to value: Int) {
        let value = min(max(value, Self.least), 100 - Self.least * (parts.count - 1))
        let rest = 100 - value
        if parts.count == 2 {
            parts[1 - i] = rest
        } else if i == 1 {
            parts[0] = min(max((rest + parts[0] - parts[2]) / 2, Self.least), rest - Self.least)
            parts[2] = rest - parts[0]
        } else {
            parts[1] = max(rest - parts[2 - i], Self.least)
            parts[2 - i] = rest - parts[1]
        }
        parts[i] = value
    }

    /// Moves the divider after part `i` to `percent` of the display. Only the parts beside it change.
    public mutating func moveDivider(_ i: Int, to percent: Int) {
        let start = parts[..<i].reduce(0, +), both = parts[i] + parts[i + 1]
        parts[i] = min(max(percent - start, Self.least), both - Self.least)
        parts[i + 1] = both - parts[i]
    }
}
