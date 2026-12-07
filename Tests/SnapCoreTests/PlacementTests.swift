import CoreGraphics
import SnapCore
import Testing

private func resolve(_ action: SnapAction, _ w: CGFloat, _ h: CGFloat, _ display: Display = .main) -> CGRect {
    Placement.resolve(actual: CGSize(width: w, height: h), target: Targets.rect(for: action, in: display.visible)!, display: display)
}

@Suite struct PlacementTests {
    /// A minimum size larger than the target.
    @Test func tooLargeGrowsAwayFromTheEdge() {
        #expect(resolve(.leftHalf, 900, 879) == rect(0, 33, 900, 879))
        #expect(resolve(.rightHalf, 900, 879) == rect(612, 33, 900, 879))
        #expect(resolve(.bottomRight, 900, 600) == rect(612, 312, 900, 600))
        #expect(resolve(.centreThird, 700, 879) == rect(406, 33, 700, 879))
    }

    /// A fixed size or size steps smaller than the target.
    @Test func tooSmallStaysAtTheEdge() {
        #expect(resolve(.topLeft, 300, 200) == rect(0, 33, 300, 200))
        #expect(resolve(.topRight, 300, 200) == rect(1212, 33, 300, 200))
        #expect(resolve(.bottomLeft, 300, 200) == rect(0, 712, 300, 200))
        #expect(resolve(.bottomRight, 300, 200) == rect(1212, 712, 300, 200))
        #expect(resolve(.centreThird, 300, 200) == rect(606, 33, 300, 200))
        #expect(resolve(.rightHalf, 750, 870) == rect(762, 33, 750, 870))
        #expect(resolve(.maximise, 300, 200) == rect(0, 33, 300, 200))
    }

    @Test func largerThanTheDisplayKeepsTheTopLeftVisible() {
        #expect(resolve(.bottomRight, 2000, 1200) == rect(0, 33, 2000, 1200))
        #expect(resolve(.centreThird, 2000, 400) == rect(0, 33, 2000, 400))
    }

    @Test(arguments: Display.all, SnapAction.allCases)
    func neverLeavesTheVisibleFrame(display: Display, action: SnapAction) {
        guard let target = Targets.rect(for: action, in: display.visible) else { return }
        #expect(Placement.resolve(actual: target.size, target: target, display: display) == target)
        for size in [CGSize(width: 301, height: 201), CGSize(width: 1111, height: 777)] {
            let placed = Placement.resolve(actual: size, target: target, display: display)
            #expect(display.visible.contains(placed))
            #expect(placed.size == size)
        }
    }

    @Test func centreKeepsTheSize() {
        #expect(Placement.centre(CGSize(width: 500, height: 379), in: .main) == rect(506, 283, 500, 379))
        #expect(Placement.centre(CGSize(width: 520, height: 455), in: .left) == rect(-1220, 275, 520, 455))
        #expect(Placement.centre(CGSize(width: 2000, height: 1200), in: .main) == rect(0, 33, 2000, 1200))
    }

    @Test(arguments: Display.all, [SnapAction.leftHalf, .rightHalf, .maximise, .topLeft, .bottomRight, .leftThird, .rightThird])
    func snappedWindowsStaySnappedOnTheNextDisplay(to: Display, action: SnapAction) throws {
        let frame = try #require(Targets.rect(for: action, in: Display.main.visible))
        let expected = try #require(Targets.rect(for: action, in: to.visible))
        let moved = Placement.nextDisplay(frame: frame, from: .main, to: to)
        #expect(moved.isClose(to: expected, tolerance: 1))
        #expect(to.visible.contains(moved))
    }

    @Test func nextDisplayClampsWindowsThatWerePartlyOffScreen() {
        let offRight = Placement.nextDisplay(frame: rect(1400, 800, 756, 400), from: .main, to: .left)
        #expect(offRight.maxX == Display.left.visible.maxX && offRight.maxY == Display.left.visible.maxY)
        #expect(offRight.width == 960)
        #expect(Placement.nextDisplay(frame: rect(-500, -100, 3000, 2000), from: .main, to: .above) == Display.above.visible)
    }

    @Test func dragAwayKeepsThePointerAtTheSamePartOfTheTitleBar() {
        // Held in the middle, at the left end and at three quarters.
        #expect(Placement.dragAway(frame: rect(0, 40, 1500, 900), width: 600, grabbedAt: 750) == 450)
        #expect(Placement.dragAway(frame: rect(-20, 40, 1500, 900), width: 600, grabbedAt: 0) == -20)
        #expect(Placement.dragAway(frame: rect(100, 40, 400, 900), width: 800, grabbedAt: 300) == -200)
    }
}
