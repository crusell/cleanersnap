import CoreGraphics
import SnapCore
import Testing

@Suite struct TargetsTests {
    @Test(arguments: [
        (SnapAction.leftHalf, rect(0, 33, 756, 879)),
        (.rightHalf, rect(756, 33, 756, 879)),
        (.maximise, rect(0, 33, 1512, 879)),
        (.topLeft, rect(0, 33, 756, 440)),
        (.topRight, rect(756, 33, 756, 440)),
        (.bottomLeft, rect(0, 473, 756, 439)),
        (.bottomRight, rect(756, 473, 756, 439)),
        (.leftThird, rect(0, 33, 504, 879)),
        (.centreThird, rect(504, 33, 504, 879)),
        (.rightThird, rect(1008, 33, 504, 879)),
    ])
    func everyPositionOnOneDisplay(action: SnapAction, expected: CGRect) {
        #expect(Targets.rect(for: action, in: Display.main.visible) == expected)
    }

    @Test(arguments: [SnapAction.restore, .centre, .nextDisplay])
    func otherActionsHaveNoTarget(action: SnapAction) {
        #expect(Targets.rect(for: action, in: Display.main.visible) == nil)
    }

    @Test(arguments: [
        (Display.dockLeft, rect(70, 33, 721, 949)),
        (.dockRight, rect(0, 33, 721, 949)),
        (.right, rect(1512, 25, 1280, 1415)),
        (.left, rect(-1920, -25, 960, 1055)),
        (.above, rect(-200, -1055, 960, 1055)),
    ])
    func leftHalfOnOtherDisplays(display: Display, expected: CGRect) {
        #expect(Targets.rect(for: .leftHalf, in: display.visible) == expected)
    }

    @Test(arguments: Display.all, [
        [SnapAction.leftHalf, .rightHalf],
        [.topLeft, .topRight, .bottomLeft, .bottomRight],
        [.leftThird, .centreThird, .rightThird],
    ])
    func groupsFillTheVisibleFrameInWholePoints(display: Display, group: [SnapAction]) throws {
        let rects = try group.map { try #require(Targets.rect(for: $0, in: display.visible)) }
        #expect(rects.allSatisfy { $0 == $0.integral && display.visible.contains($0) })
        #expect(rects.reduce(0) { $0 + $1.width * $1.height } == display.visible.width * display.visible.height)
        for (i, a) in rects.enumerated() {
            for b in rects[(i + 1)...] { #expect(a.intersection(b).isEmpty) }
        }
    }

    @Test(arguments: [
        (SnapAction.leftHalf, [rect(0, 33, 756, 879), rect(0, 33, 1008, 879), rect(0, 33, 504, 879), rect(0, 33, 756, 879)]),
        (.rightHalf, [rect(756, 33, 756, 879), rect(504, 33, 1008, 879), rect(1008, 33, 504, 879), rect(756, 33, 756, 879)]),
    ])
    func repeatingAHalfCycles(action: SnapAction, expected: [CGRect]) throws {
        var current = rect(300, 200, 640, 480)
        for step in expected {
            current = try #require(Targets.cycle(current: current, action: action, display: .main))
            #expect(current == step)
        }
    }

    @Test func cycleToleratesTwoPoints() {
        #expect(Targets.cycle(current: rect(0, 33, 758, 877), action: .leftHalf, display: .main)?.width == 1008)
        #expect(Targets.cycle(current: rect(0, 33, 759, 879), action: .leftHalf, display: .main)?.width == 756)
    }

    @Test func oppositeHalfAndOtherActionsDoNotCycle() {
        #expect(Targets.cycle(current: rect(0, 33, 756, 879), action: .rightHalf, display: .main) == rect(756, 33, 756, 879))
        #expect(Targets.cycle(current: rect(0, 33, 504, 879), action: .leftThird, display: .main) == rect(0, 33, 504, 879))
        #expect(Targets.cycle(current: .zero, action: .restore, display: .main) == nil)
    }
}
