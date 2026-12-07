import CoreGraphics

public enum Placement {
    /// Where to put a window that took the size `actual` instead of the target's.
    /// It keeps to the display edge the target touches: the top or left one if it touches both,
    /// and centred on the target if it touches neither.
    public static func resolve(actual: CGSize, target: CGRect, display: Display) -> CGRect {
        let v = display.visible
        func origin(_ size: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ visibleLo: CGFloat, _ visibleHi: CGFloat) -> CGFloat {
            if abs(lo - visibleLo) <= 1 { return lo }
            if abs(hi - visibleHi) <= 1 { return hi - size }
            return ((lo + hi - size) / 2).rounded()
        }
        return clamp(CGRect(x: origin(actual.width, target.minX, target.maxX, v.minX, v.maxX),
                            y: origin(actual.height, target.minY, target.maxY, v.minY, v.maxY),
                            width: actual.width, height: actual.height), into: v)
    }

    /// The middle of the display, size unchanged.
    public static func centre(_ size: CGSize, in display: Display) -> CGRect {
        let v = display.visible
        return clamp(CGRect(x: (v.midX - size.width / 2).rounded(), y: (v.midY - size.height / 2).rounded(),
                            width: size.width, height: size.height), into: v)
    }

    /// The same relative position and size on another display.
    public static func nextDisplay(frame: CGRect, from: Display, to: Display) -> CGRect {
        let a = from.visible, b = to.visible
        let sx = b.width / a.width, sy = b.height / a.height
        var r = CGRect(left: b.minX + (frame.minX - a.minX) * sx, top: b.minY + (frame.minY - a.minY) * sy,
                       right: b.minX + (frame.maxX - a.minX) * sx, bottom: b.minY + (frame.maxY - a.minY) * sy)
        r.size.width = min(r.width, b.width)
        r.size.height = min(r.height, b.height)
        return clamp(r, into: b)
    }

    /// Where a dragged window that went from `frame` to another width belongs,
    /// so that the pointer holds it at the same part of its title bar.
    public static func dragAway(frame: CGRect, width: CGFloat, grabbedAt x: CGFloat) -> CGFloat {
        (frame.minX + x * (1 - width / frame.width)).rounded()
    }

    /// Moves `r` inside `v`. If it is too large, its top left corner is the part that stays visible.
    private static func clamp(_ r: CGRect, into v: CGRect) -> CGRect {
        CGRect(x: max(v.minX, min(r.minX, v.maxX - r.width)), y: max(v.minY, min(r.minY, v.maxY - r.height)),
               width: r.width, height: r.height)
    }
}
