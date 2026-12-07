import AppKit
import SnapCore

enum Displays {
    /// Read afresh for every use, so Dock, menu bar and display changes need no tracking.
    static func current() -> [Display] {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else { return [] }
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
        return screens.map { screen in
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            return Display(id: id ?? kCGNullDirectDisplay, frame: flip(screen.frame), visible: flip(screen.visibleFrame))
        }
    }
}
