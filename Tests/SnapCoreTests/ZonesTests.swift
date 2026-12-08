import CoreGraphics
import SnapCore
import Testing

private func zone(_ x: CGFloat, _ y: CGFloat, _ displays: Display...) -> Zone? {
    Zones.action(at: CGPoint(x: x, y: y), displays: displays)
}

@Suite struct ZonesTests {
    /// Offsets from the display's own corner; every display in the fixtures is at least 1512 x 982.
    @Test(arguments: Display.all)
    func everyZone(display: Display) {
        let f = display.frame
        func action(_ x: CGFloat, _ y: CGFloat) -> SnapAction? { zone(f.minX + x, f.minY + y, display)?.action }
        let w = f.width, h = f.height

        #expect(action(0, h / 2) == .leftHalf)
        #expect(action(3.9, h / 2) == .leftHalf)
        #expect(action(4, h / 2) == nil)
        #expect(action(w - 0.1, h / 2) == .rightHalf)
        #expect(action(w - 4, h / 2) == .rightHalf)
        #expect(action(w - 4.1, h / 2) == nil)
        #expect(action(w / 2, 0) == .maximise)
        #expect(action(w / 2, 4) == nil)
        #expect(action(w / 2, h - 4.1) == nil)

        // Each corner from both of its edges, and the first point past it.
        #expect(action(0, 0) == .topLeft)
        #expect(action(99, 0) == .topLeft)
        #expect(action(0, 99) == .topLeft)
        #expect(action(100, 0) == .maximise)
        #expect(action(0, 100) == .leftHalf)
        #expect(action(w - 0.1, 0) == .topRight)
        #expect(action(w - 100, 0) == .topRight)
        #expect(action(w - 1, 99) == .topRight)
        #expect(action(w - 101, 0) == .maximise)
        #expect(action(0, h - 0.1) == .bottomLeft)
        #expect(action(99, h - 1) == .bottomLeft)
        #expect(action(0, h - 100) == .bottomLeft)
        #expect(action(0, h - 101) == .leftHalf)
        #expect(action(w - 0.1, h - 0.1) == .bottomRight)
        #expect(action(w - 100, h - 1) == .bottomRight)
        #expect(action(w - 1, h - 100) == .bottomRight)
        #expect(action(50, 50) == nil)

        // The bottom edge between the corners, in three equal parts.
        let part = (w - 200) / 3
        #expect(action(100, h - 1) == .leftThird)
        #expect(action(100 + part - 1, h - 1) == .leftThird)
        #expect(action(100 + part + 1, h - 1) == .centreThird)
        #expect(action(100 + 2 * part - 1, h - 1) == .centreThird)
        #expect(action(100 + 2 * part + 1, h - 1) == .rightThird)
        #expect(action(w - 101, h - 1) == .rightThird)
    }

    @Test(arguments: [Display.standing, .standingLeft])
    func standingDisplay(display: Display) {
        let f = display.frame, w = f.width, h = f.height
        func action(_ x: CGFloat, _ y: CGFloat) -> SnapAction? { zone(f.minX + x, f.minY + y, display)?.action }
        // The left side between the corners, in three equal parts.
        let part = (h - 200) / 3
        #expect(action(0, 100) == .leftThird)
        #expect(action(0, 100 + part - 1) == .leftThird)
        #expect(action(0, 100 + part + 1) == .centreThird)
        #expect(action(0, 100 + 2 * part - 1) == .centreThird)
        #expect(action(0, 100 + 2 * part + 1) == .rightThird)
        #expect(action(0, h - 101) == .rightThird)
        // The right side, in two.
        #expect(action(w - 1, 100) == .topHalf)
        #expect(action(w - 1, h / 2 - 1) == .topHalf)
        #expect(action(w - 1, h / 2) == .bottomHalf)
        #expect(action(w - 1, h - 101) == .bottomHalf)
        #expect(action(100, h - 1) == .leftHalf)
        #expect(action(w / 2 - 1, h - 1) == .leftHalf)
        #expect(action(w / 2, h - 1) == .rightHalf)
        #expect(action(w - 101, h - 1) == .rightHalf)
        #expect(action(w / 2, 0) == .maximise)
        #expect(action(0, 99) == .topLeft)
        #expect(action(w - 1, h - 100) == .bottomRight)
    }

    @Test func onlyTheSharedSideOfAStandingDisplayNeedsDwell() {
        #expect(zone(1512, 500, .main, .standing) == Zone(.centreThird, .standing, dwell: true))
        #expect(zone(2591, 500, .main, .standing) == Zone(.topHalf, .standing, dwell: false))
    }

    @Test func outsideEveryDisplayIsNoZone() {
        #expect(zone(-1, 500, .main) == nil)
        #expect(zone(2000, 1439, .main, .above) == nil)
    }

    @Test func sideBySideSharedEdgeNeedsDwell() {
        #expect(zone(1511, 500, .main, .right) == Zone(.rightHalf, .main, dwell: true))
        #expect(zone(1512, 500, .main, .right) == Zone(.leftHalf, .right, dwell: true))
        #expect(zone(0, 500, .main, .right) == Zone(.leftHalf, .main, dwell: false))
        // The larger display reaches below main, where its left edge is an outer edge.
        #expect(zone(1512, 981, .main, .right)?.needsDwell == true)
        #expect(zone(1512, 982, .main, .right) == Zone(.leftHalf, .right, dwell: false))
    }

    @Test func displayToTheLeftWithNegativeX() {
        #expect(zone(-1, 500, .main, .left) == Zone(.rightHalf, .left, dwell: true))
        #expect(zone(0, 500, .main, .left) == Zone(.leftHalf, .main, dwell: true))
        #expect(zone(-1920, 500, .main, .left) == Zone(.leftHalf, .left, dwell: false))
        #expect(zone(-1, -20, .main, .left) == Zone(.topRight, .left, dwell: false))
    }

    @Test func displayAbove() {
        #expect(zone(700, 0, .main, .above) == Zone(.maximise, .main, dwell: true))
        #expect(zone(700, -1, .main, .above) == Zone(.centreThird, .above, dwell: true))
        #expect(zone(700, -1080, .main, .above) == Zone(.maximise, .above, dwell: false))
        #expect(zone(-50, -1, .main, .above)?.needsDwell == false)
    }

    @Test func cornerNeedsDwellIfEitherTouchedEdgeIsShared() {
        #expect(zone(1511, 0, .main, .right) == Zone(.topRight, .main, dwell: true))
        #expect(zone(1450, 0, .main, .right) == Zone(.topRight, .main, dwell: false))
        #expect(zone(0, 0, .main, .right) == Zone(.topLeft, .main, dwell: false))
    }
}

private extension Zone {
    init(_ action: SnapAction, _ display: Display, dwell: Bool) {
        self.init(action: action, display: display, needsDwell: dwell)
    }
}
