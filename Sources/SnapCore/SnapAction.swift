public enum SnapAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf, maximise
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centreThird, rightThird
    case restore, centre, nextDisplay
    case tile, makeMain, float, keepApp
}

extension SnapAction {
    /// The order and headings used wherever all actions are listed.
    public static let groups: [(title: String, actions: [SnapAction])] = [
        ("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf]),
        ("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        ("Thirds", [.leftThird, .centreThird, .rightThird]),
        ("Other", [.maximise, .restore, .centre, .nextDisplay]),
        ("Tiling (Beta)", [.tile, .makeMain, .float, .keepApp]),
    ]

    public var isBeta: Bool { self == .tile || needsTiling }

    /// Switches something on or off for a display instead of moving a window.
    public var isSwitch: Bool { self == .tile || self == .keepApp }

    /// Does nothing unless a display is tiled.
    public var needsTiling: Bool { self == .makeMain || self == .float || self == .keepApp }

    public var title: String {
        switch self {
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
        case .topHalf: "Top half"
        case .bottomHalf: "Bottom half"
        case .maximise: "Maximise"
        case .topLeft: "Top left quarter"
        case .topRight: "Top right quarter"
        case .bottomLeft: "Bottom left quarter"
        case .bottomRight: "Bottom right quarter"
        case .leftThird: "Left third"
        case .centreThird: "Centre third"
        case .rightThird: "Right third"
        case .restore: "Restore"
        case .centre: "Centre"
        case .nextDisplay: "Next display"
        case .tile: "Tile this display"
        case .makeMain: "Make main window"
        case .float: "Float window"
        case .keepApp: "Keep app on this display"
        }
    }
}
