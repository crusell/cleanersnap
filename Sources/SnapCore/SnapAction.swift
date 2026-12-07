public enum SnapAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, maximise
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centreThird, rightThird
    case restore, centre, nextDisplay
}
