import AppKit
import SnapCore

enum Displays {
    /// Read afresh for every use, so Dock, menu bar and display changes need no tracking.
    static func current() -> [Display] {
        let screens = NSScreen.screens, settings = Settings.shared
        return screens.map { screen in
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            return Display(id: id ?? kCGNullDirectDisplay, frame: flip(screen.frame), visible: flip(screen.visibleFrame),
                           halves: settings.halves, thirds: settings.thirds)
        }
    }

    /// Between AppKit's coordinates and the global ones used everywhere else, either way.
    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - r.maxY, width: r.width, height: r.height)
    }
}
