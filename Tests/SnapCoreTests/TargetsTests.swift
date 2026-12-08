import CoreGraphics
import SnapCore
import Testing

@Suite struct TargetsTests {
    @Test(arguments: [
        (SnapAction.leftHalf, rect(0, 33, 756, 879)),
        (.rightHalf, rect(756, 33, 756, 879)),
        (.topHalf, rect(0, 33, 1512, 440)),
        (.bottomHalf, rect(0, 473, 1512, 439)),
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
        #expect(Targets.rect(for: action, on: Display.main) == expected)
    }

    @Test(arguments: [SnapAction.restore, .centre, .nextDisplay])
    func otherActionsHaveNoTarget(action: SnapAction) {
        #expect(Targets.rect(for: action, on: Display.main) == nil)
    }

    @Test(arguments: [
        (Display.dockLeft, rect(70, 33, 721, 949)),
        (.dockRight, rect(0, 33, 721, 949)),
        (.right, rect(1512, 25, 1280, 1415)),
        (.left, rect(-1920, -25, 960, 1055)),
        (.above, rect(-200, -1055, 960, 1055)),
    ])
    func leftHalfOnOtherDisplays(display: Display, expected: CGRect) {
        #expect(Targets.rect(for: .leftHalf, on: display) == expected)
    }

    @Test(arguments: Display.all + [.standing, .standingLeft], [
        [SnapAction.leftHalf, .rightHalf],
        [.topHalf, .bottomHalf],
        [.topLeft, .topRight, .bottomLeft, .bottomRight],
        [.leftThird, .centreThird, .rightThird],
    ])
    func groupsFillTheVisibleFrameInWholePoints(display: Display, group: [SnapAction]) throws {
        let rects = try group.map { try #require(Targets.rect(for: $0, on: display)) }
        #expect(rects.allSatisfy { $0 == $0.integral && display.visible.contains($0) })
        #expect(rects.reduce(0) { $0 + $1.width * $1.height } == display.visible.width * display.visible.height)
        for (i, a) in rects.enumerated() {
            for b in rects[(i + 1)...] { #expect(a.intersection(b).isEmpty) }
        }
    }

    @Test(arguments: [
        (SnapAction.leftHalf, [rect(0, 33, 756, 879), rect(0, 33, 1008, 879), rect(0, 33, 504, 879), rect(0, 33, 756, 879)]),
        (.rightHalf, [rect(756, 33, 756, 879), rect(504, 33, 1008, 879), rect(1008, 33, 504, 879), rect(756, 33, 756, 879)]),
        (.topHalf, [rect(0, 33, 1512, 440), rect(0, 33, 1512, 586), rect(0, 33, 1512, 293), rect(0, 33, 1512, 440)]),
        (.bottomHalf, [rect(0, 473, 1512, 439), rect(0, 326, 1512, 586), rect(0, 619, 1512, 293), rect(0, 473, 1512, 439)]),
    ])
    func repeatingAHalfCycles(action: SnapAction, expected: [CGRect]) throws {
        var current = rect(300, 200, 640, 480)
        for step in expected {
            current = try #require(Targets.cycle(current: current, action: action, display: .main))
            #expect(current == step)
        }
    }

    @Test(arguments: [
        (SnapAction.leftThird, rect(1512, -375, 1080, 632)),
        (.centreThird, rect(1512, 257, 1080, 631)),
        (.rightThird, rect(1512, 888, 1080, 632)),
        (.leftHalf, rect(1512, -375, 540, 1895)),
    ])
    func onlyThirdsTurnOnAStandingDisplay(action: SnapAction, expected: CGRect) {
        #expect(Targets.rect(for: action, on: .standing) == expected)
    }

    @Test(arguments: Display.all + [.standing, .standingLeft], [
        [SnapAction.leftHalf, .rightHalf], [.topHalf, .bottomHalf], [.leftThird, .centreThird, .rightThird],
    ])
    func chosenSizesFillTheVisibleFrame(display: Display, group: [SnapAction]) throws {
        for size in 10...80 {
            var display = display
            display.halves.set(0, to: size)
            display.thirds.set(0, to: size)
            let rects = try group.map { try #require(Targets.cycle(current: .zero, action: $0, display: display)) }
            #expect(rects.reduce(0) { $0 + $1.width * $1.height } == display.visible.width * display.visible.height)
            #expect(rects[0].intersection(rects[1]).isEmpty)
        }
    }

    @Test func chosenSizes() {
        var display = Display.main
        display.thirds.set(1, to: 50)
        display.halves.set(0, to: 65)
        #expect(Targets.rect(for: .centreThird, on: display) == rect(378, 33, 756, 879))
        // Two thirds would look the same, so one third is next.
        #expect(Targets.cycle(current: rect(0, 33, 983, 879), action: .leftHalf, display: display)?.width == 504)
        #expect(Targets.cycle(current: rect(0, 33, 504, 879), action: .leftHalf, display: display)?.width == 983)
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
