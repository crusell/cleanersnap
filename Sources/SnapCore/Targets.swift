import CoreGraphics

public enum Targets {
    /// Where a positional action puts a window; nil for restore, centre and next display.
    public static func rect(for action: SnapAction, in visible: CGRect) -> CGRect? {
        switch action {
        case .leftHalf: cut(visible, x: 0, 1 / 2)
        case .rightHalf: cut(visible, x: 1 / 2, 1)
        case .maximise: cut(visible, x: 0, 1)
        case .topLeft: cut(visible, x: 0, 1 / 2, y: 0, 1 / 2)
        case .topRight: cut(visible, x: 1 / 2, 1, y: 0, 1 / 2)
        case .bottomLeft: cut(visible, x: 0, 1 / 2, y: 1 / 2, 1)
        case .bottomRight: cut(visible, x: 1 / 2, 1, y: 1 / 2, 1)
        case .leftThird: cut(visible, x: 0, 1 / 3)
        case .centreThird: cut(visible, x: 1 / 3, 2 / 3)
        case .rightThird: cut(visible, x: 2 / 3, 1)
        case .restore, .centre, .nextDisplay: nil
        }
    }

    /// As `rect(for:in:)`, but repeating a left or right half goes half, two thirds, one third, half.
    /// `current` is `RestoreTable.target(for:at:)` if there is one, otherwise the window's frame.
    public static func cycle(current: CGRect, action: SnapAction, display: Display) -> CGRect? {
        let visible = display.visible
        let steps: [CGRect]
        switch action {
        case .leftHalf: steps = [cut(visible, x: 0, 1 / 2), cut(visible, x: 0, 2 / 3), cut(visible, x: 0, 1 / 3)]
        case .rightHalf: steps = [cut(visible, x: 1 / 2, 1), cut(visible, x: 1 / 3, 1), cut(visible, x: 2 / 3, 1)]
        default: return rect(for: action, in: visible)
        }
        guard let i = steps.firstIndex(where: { current.isClose(to: $0) }) else { return steps[0] }
        return steps[(i + 1) % steps.count]
    }

    /// Rounds the edges, not the sizes, so neighbours meet without a gap or an overlap.
    private static func cut(_ r: CGRect, x x0: CGFloat, _ x1: CGFloat, y y0: CGFloat = 0, _ y1: CGFloat = 1) -> CGRect {
        CGRect(left: r.minX + r.width * x0, top: r.minY + r.height * y0,
               right: r.minX + r.width * x1, bottom: r.minY + r.height * y1)
    }
}

extension CGRect {
    /// A rectangle from its edges, each rounded to a whole point.
    init(left: CGFloat, top: CGFloat, right: CGFloat, bottom: CGFloat) {
        let x = left.rounded(), y = top.rounded()
        self.init(x: x, y: y, width: right.rounded() - x, height: bottom.rounded() - y)
    }
}
