/// The macOS settings that tile windows when they are dragged. macOS has them on unless told otherwise.
public struct SystemTiling: Equatable, Sendable {
    /// macOS would act on the same drags, so CleanerSnap leaves them alone.
    public let pausesDragging: Bool
    /// macOS fills the screen with a window dragged to the menu bar, so CleanerSnap leaves the top edge alone.
    public let takesTopEdge: Bool
    /// Holding Option while dragging a window makes macOS tile it.
    public let usesOption: Bool

    /// `setting` reads a key of com.apple.WindowManager, nil if it is missing.
    public init(ignored: Bool, setting: (String) -> Bool?) {
        let edges = setting("EnableTilingByEdgeDrag") ?? true
        // Never touched, System Settings shows it as off once the edge setting is off.
        let top = setting("EnableTopTilingByEdgeDrag") ?? edges
        pausesDragging = !ignored && edges
        takesTopEdge = !ignored && top
        usesOption = setting("EnableTilingOptionAccelerator") ?? true
    }
}
