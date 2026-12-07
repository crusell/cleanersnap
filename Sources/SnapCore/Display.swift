import CoreGraphics

/// A display in global points: origin at the top left of the primary display, y down.
public struct Display: Equatable, Sendable {
    public var id: CGDirectDisplayID
    public var frame: CGRect
    /// The frame without the menu bar and the Dock.
    public var visible: CGRect

    public init(id: CGDirectDisplayID, frame: CGRect, visible: CGRect) {
        self.id = id
        self.frame = frame
        self.visible = visible
    }
}

extension CGRect {
    /// Apps may round what they are asked for, so frames are compared with some slack.
    public func isClose(to other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}
