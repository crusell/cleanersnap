import CoreGraphics
import Foundation
import SnapCore

/// Asks WindowServer about windows. It answers even if the app that owns the window does not.
nonisolated enum WindowProbe {
    /// The front window at the point, if it is an ordinary window. CleanerSnap's own windows are looked through.
    static func window(at point: CGPoint) -> (id: CGWindowID, pid: pid_t, frame: CGRect)? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [NSDictionary] ?? []
        for info in list where info[kCGWindowLayer] as? Int == 0 {
            guard let frame = bounds(info), frame.contains(point), info[kCGWindowAlpha] as? Double != 0,
                  let pid = info[kCGWindowOwnerPID] as? pid_t, pid != getpid(),
                  let id = info[kCGWindowNumber] as? CGWindowID else { continue }
            return (id, pid, frame)
        }
        return nil
    }

    static func frame(of id: CGWindowID) -> CGRect? {
        // The array holds the numbers themselves, not objects.
        var value = UnsafeRawPointer(bitPattern: UInt(id))
        let ids = CFArrayCreate(nil, &value, 1, nil)
        return (CGWindowListCreateDescriptionFromArray(ids) as? [NSDictionary])?.first.flatMap(bounds)
    }

    private static func bounds(_ info: NSDictionary) -> CGRect? {
        (info[kCGWindowBounds] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}
