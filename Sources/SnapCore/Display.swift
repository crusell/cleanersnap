import CoreGraphics

/// A display in global points: origin at the top left of the primary display, y down.
public struct Display: Equatable, Sendable {
    public var id: CGDirectDisplayID
    public var frame: CGRect
    /// The frame without the menu bar and the Dock.
    public var visible: CGRect
    /// The sizes the user has chosen.
    public var halves: Split, thirds: Split

    /// Taller than it is wide. The whole frame counts, so the Dock cannot change the answer.
    public var isStanding: Bool { frame.height > frame.width }

    public init(id: CGDirectDisplayID, frame: CGRect, visible: CGRect, halves: Split = .halves, thirds: Split = .thirds) {
        self.id = id
        self.frame = frame
        self.visible = visible
        self.halves = halves
        self.thirds = thirds
    }
}

extension [Display] {
    /// As `index(holding:)`.
    public func holding(_ rect: CGRect) -> Display? { index(holding: rect).map { self[$0] } }

    /// The display with the largest part of `rect`, or the nearest one if it is on none.
    public func index(holding rect: CGRect) -> Int? {
        func area(_ i: Int) -> CGFloat {
            let part = self[i].frame.intersection(rect)
            return part.isNull ? 0 : part.width * part.height
        }
        func distance(_ i: Int) -> CGFloat {
            let f = self[i].frame
            return hypot(Swift.max(f.minX - rect.midX, 0, rect.midX - f.maxX), Swift.max(f.minY - rect.midY, 0, rect.midY - f.maxY))
        }
        return indices.min { area($0) != area($1) ? area($0) > area($1) : distance($0) < distance($1) }
    }
}

extension CGRect {
    /// Apps may round what they are asked for, so frames are compared with some slack.
    public func isClose(to other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}
