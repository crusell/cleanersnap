/// The macOS settings that tile windows when they are dragged. macOS has them on unless told otherwise.
public struct SystemTiling: Equatable, Sendable {
    /// macOS would act on the same drags, so CleanerSnap leaves them alone.
    public let pausesDragging: Bool
    /// Holding Option while dragging a window makes macOS tile it.
    public let usesOption: Bool

    /// `setting` reads a key of com.apple.WindowManager, nil if it is missing.
    public init(ignored: Bool, setting: (String) -> Bool?) {
        let edges = setting("EnableTilingByEdgeDrag") ?? true
        let top = setting("EnableTopTilingByEdgeDrag") ?? true
        pausesDragging = !ignored && (edges || top)
        usesOption = setting("EnableTilingOptionAccelerator") ?? true
    }
}
