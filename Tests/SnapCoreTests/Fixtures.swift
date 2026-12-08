import CoreGraphics
import SnapCore

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

extension Display {
    /// Primary laptop display: 33 pt menu bar, Dock at the bottom.
    static let main = Display(id: 1, frame: rect(0, 0, 1512, 982), visible: rect(0, 33, 1512, 879))
    static let dockLeft = Display(id: 1, frame: rect(0, 0, 1512, 982), visible: rect(70, 33, 1442, 949))
    static let dockRight = Display(id: 1, frame: rect(0, 0, 1512, 982), visible: rect(0, 33, 1442, 949))
    /// Larger, to the right of main, tops aligned.
    static let right = Display(id: 2, frame: rect(1512, 0, 2560, 1440), visible: rect(1512, 25, 2560, 1415))
    /// To the left of main, reaching higher and lower than it.
    static let left = Display(id: 3, frame: rect(-1920, -50, 1920, 1080), visible: rect(-1920, -25, 1920, 1055))
    /// Above main and wider than it.
    static let above = Display(id: 4, frame: rect(-200, -1080, 1920, 1080), visible: rect(-200, -1055, 1920, 1055))

    /// Turned on its side, to the right of main.
    static let standing = Display(id: 5, frame: rect(1512, -400, 1080, 1920), visible: rect(1512, -375, 1080, 1895))
    static let standingLeft = Display(id: 6, frame: rect(-1440, 0, 1440, 2560), visible: rect(-1440, 25, 1440, 2465))

    /// The wide ones.
    static let all: [Display] = [.main, .dockLeft, .dockRight, .right, .left, .above]
}
