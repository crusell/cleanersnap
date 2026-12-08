import CoreGraphics

public enum Targets {
    /// Where a positional action puts a window; nil for the others.
    public static func rect(for action: SnapAction, on display: Display) -> CGRect? {
        let visible = display.visible, half = display.halves.dividers[0], thirds = display.thirds.dividers
        return switch action {
        case .leftHalf: cut(visible, x: 0, half)
        case .rightHalf: cut(visible, x: half, 1)
        case .topHalf: cut(visible, x: 0, 1, y: 0, half)
        case .bottomHalf: cut(visible, x: 0, 1, y: half, 1)
        case .maximise: cut(visible, x: 0, 1)
        case .topLeft: cut(visible, x: 0, 1 / 2, y: 0, 1 / 2)
        case .topRight: cut(visible, x: 1 / 2, 1, y: 0, 1 / 2)
        case .bottomLeft: cut(visible, x: 0, 1 / 2, y: 1 / 2, 1)
        case .bottomRight: cut(visible, x: 1 / 2, 1, y: 1 / 2, 1)
        // On a standing display the thirds go from top to bottom.
        case .leftThird where display.isStanding: cut(visible, x: 0, 1, y: 0, thirds[0])
        case .centreThird where display.isStanding: cut(visible, x: 0, 1, y: thirds[0], thirds[1])
        case .rightThird where display.isStanding: cut(visible, x: 0, 1, y: thirds[1], 1)
        case .leftThird: cut(visible, x: 0, thirds[0])
        case .centreThird: cut(visible, x: thirds[0], thirds[1])
        case .rightThird: cut(visible, x: thirds[1], 1)
        case .restore, .centre, .nextDisplay, .tile, .makeMain, .float, .keepApp: nil
        }
    }

    /// As `rect(for:on:)`, but repeating a half goes half, two thirds, one third, half.
    /// `current` is `RestoreTable.target(for:at:)` if there is one, otherwise the window's frame.
    public static func cycle(current: CGRect, action: SnapAction, display: Display) -> CGRect? {
        let visible = display.visible, half = display.halves.dividers[0]
        // A step of nearly the same size as the half would look as if nothing happened.
        func edges(_ others: CGFloat...) -> [CGFloat] { [half] + others.filter { abs($0 - half) >= 0.05 } }
        let steps: [CGRect]
        switch action {
        case .leftHalf: steps = edges(2 / 3, 1 / 3).map { cut(visible, x: 0, $0) }
        case .rightHalf: steps = edges(1 / 3, 2 / 3).map { cut(visible, x: $0, 1) }
        case .topHalf: steps = edges(2 / 3, 1 / 3).map { cut(visible, x: 0, 1, y: 0, $0) }
        case .bottomHalf: steps = edges(1 / 3, 2 / 3).map { cut(visible, x: 0, 1, y: $0, 1) }
        default: return rect(for: action, on: display)
        }
        guard let i = steps.firstIndex(where: { current.isClose(to: $0) }) else { return steps[0] }
        return steps[(i + 1) % steps.count]
    }

    /// Where any action puts a window that is at `frame`, and on which display; nil if there is nothing to do.
    /// `snappedTo` is `RestoreTable.target(for:at:)`, `earlier` is `RestoreTable.earlier(for:)`.
    public static func destination(for action: SnapAction, frame: CGRect, snappedTo: CGRect?, earlier: CGRect?,
                                   displays: [Display]) -> (rect: CGRect, display: Display)? {
        guard let i = displays.index(holding: frame) else { return nil }
        switch action {
        case .restore:
            // The display it was on may be gone or smaller now, so it is fitted into the one nearest to it.
            guard let earlier, let j = displays.index(holding: earlier) else { return nil }
            return (Placement.nextDisplay(frame: earlier, from: displays[j], to: displays[j]), displays[j])
        case .centre:
            return (Placement.centre(frame.size, in: displays[i]), displays[i])
        case .nextDisplay:
            guard displays.count > 1 else { return nil }
            let next = displays[(i + 1) % displays.count]
            return (Placement.nextDisplay(frame: snappedTo ?? frame, from: displays[i], to: next), next)
        default:
            return cycle(current: snappedTo ?? frame, action: action, display: displays[i]).map { ($0, displays[i]) }
        }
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
