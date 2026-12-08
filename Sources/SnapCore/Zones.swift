import CoreGraphics

public struct Zone: Equatable, Sendable {
    public var action: SnapAction
    public var display: Display
    /// The edge leads to another display, so the pointer may only be passing through.
    public var needsDwell: Bool

    public init(action: SnapAction, display: Display, needsDwell: Bool) {
        self.action = action
        self.display = display
        self.needsDwell = needsDwell
    }
}

public enum Zones {
    static let depth: CGFloat = 4
    static let corner: CGFloat = 100

    public static func action(at p: CGPoint, displays: [Display]) -> Zone? {
        guard let display = displays.first(where: { $0.frame.contains(p) }) else { return nil }
        let f = display.frame
        let onLeft = p.x < f.minX + depth, onRight = p.x >= f.maxX - depth
        let onTop = p.y < f.minY + depth, onBottom = p.y >= f.maxY - depth
        guard onLeft || onRight || onTop || onBottom else { return nil }

        let nearLeft = p.x < f.minX + corner, nearRight = p.x >= f.maxX - corner
        let nearTop = p.y < f.minY + corner, nearBottom = p.y >= f.maxY - corner
        let action: SnapAction
        if nearTop && nearLeft {
            action = .topLeft
        } else if nearTop && nearRight {
            action = .topRight
        } else if nearBottom && nearLeft {
            action = .bottomLeft
        } else if nearBottom && nearRight {
            action = .bottomRight
        } else if display.isStanding, onLeft {
            action = third(p.y - f.minY, of: f.height)
        } else if display.isStanding, onRight {
            action = p.y < f.midY ? .topHalf : .bottomHalf
        } else if display.isStanding, onBottom {
            action = p.x < f.midX ? .leftHalf : .rightHalf
        } else if onLeft {
            action = .leftHalf
        } else if onRight {
            action = .rightHalf
        } else if onTop {
            action = .maximise
        } else {
            action = third(p.x - f.minX, of: f.width)
        }

        func leadsToDisplay(_ x: CGFloat, _ y: CGFloat) -> Bool {
            displays.contains { $0.frame.contains(CGPoint(x: x, y: y)) }
        }
        let needsDwell = onLeft && leadsToDisplay(f.minX - 1, p.y) || onRight && leadsToDisplay(f.maxX + 1, p.y)
            || onTop && leadsToDisplay(p.x, f.minY - 1) || onBottom && leadsToDisplay(p.x, f.maxY + 1)
        return Zone(action: action, display: display, needsDwell: needsDwell)
    }

    /// The edge between its corners, in three equal parts.
    private static func third(_ distance: CGFloat, of length: CGFloat) -> SnapAction {
        let part = (distance - corner) / (length - 2 * corner)
        return part < 1 / 3 ? .leftThird : part < 2 / 3 ? .centreThird : .rightThird
    }
}
