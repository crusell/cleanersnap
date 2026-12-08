import CoreGraphics
import Foundation
import SnapCore

/// Asks WindowServer about windows. It answers even if the app that owns the window does not.
nonisolated enum WindowProbe {
    /// The front window at the point, if it is an ordinary window. CleanerSnap's own windows are looked through.
    static func window(at point: CGPoint) -> ScreenWindow? {
        list().lazy.compactMap(parse).first { $0.pid != getpid() && $0.frame.contains(point) }
    }

    /// The ordinary windows on the visible Spaces, front to back.
    static func onScreen() -> [ScreenWindow] { list().compactMap(parse) }

    private static func list() -> [NSDictionary] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [NSDictionary] ?? []
    }

    private static func parse(_ info: NSDictionary) -> ScreenWindow? {
        guard info[kCGWindowLayer] as? Int == 0, info[kCGWindowAlpha] as? Double != 0, let frame = bounds(info),
              let pid = info[kCGWindowOwnerPID] as? pid_t, let id = info[kCGWindowNumber] as? CGWindowID else { return nil }
        return ScreenWindow(id: id, pid: pid, frame: frame)
    }

    /// Every window there is, on screen or not.
    static func all() -> Set<CGWindowID> {
        let list = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [NSDictionary] ?? []
        return Set(list.compactMap { $0[kCGWindowNumber] as? CGWindowID })
    }

    static func frame(of id: CGWindowID) -> CGRect? { describe([id]).first.flatMap(bounds) }

    /// Those of the windows that have not been closed, on screen or not.
    static func existing(_ ids: Set<CGWindowID>) -> Set<CGWindowID> {
        Set(describe(Array(ids)).compactMap { $0[kCGWindowNumber] as? CGWindowID })
    }

    private static func describe(_ ids: [CGWindowID]) -> [NSDictionary] {
        // The array holds the numbers themselves, not objects.
        var values = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        let array = CFArrayCreate(nil, &values, values.count, nil)
        return CGWindowListCreateDescriptionFromArray(array) as? [NSDictionary] ?? []
    }

    private static func bounds(_ info: NSDictionary) -> CGRect? {
        (info[kCGWindowBounds] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}
