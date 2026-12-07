public enum SnapAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, maximise
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centreThird, rightThird
    case restore, centre, nextDisplay
}

extension SnapAction {
    /// The order and headings used wherever all actions are listed.
    public static let groups: [(title: String, actions: [SnapAction])] = [
        ("Halves", [.leftHalf, .rightHalf]),
        ("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        ("Thirds", [.leftThird, .centreThird, .rightThird]),
        ("Other", [.maximise, .restore, .centre, .nextDisplay]),
    ]

    public var title: String {
        switch self {
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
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
        }
    }
}
