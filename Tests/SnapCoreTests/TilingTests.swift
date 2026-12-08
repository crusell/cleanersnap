import CoreGraphics
import SnapCore
import Testing

private extension Display {
    static let ultrawide = Display(id: 7, frame: rect(0, 0, 5120, 1440), visible: rect(0, 25, 5120, 1415))
}

@Suite struct TilingTests {
    @Test(arguments: Display.all + [.standing, .standingLeft, .ultrawide], 1...9)
    func fillsTheVisibleFrameWithoutOverlap(display: Display, count: Int) {
        for ratio in [nil, 0.25, 0.6, 0.75] as [CGFloat?] {
            let frames = Tiling.frames(count: count, on: display, ratio: ratio)
            #expect(frames.count == count)
            #expect(frames.allSatisfy { $0 == $0.integral && display.visible.contains($0) })
            #expect(frames.reduce(0) { $0 + $1.width * $1.height } == display.visible.width * display.visible.height)
            for (i, a) in frames.enumerated() {
                for b in frames[(i + 1)...] { #expect(a.intersection(b).isEmpty) }
            }
        }
    }

    @Test func noWindows() { #expect(Tiling.frames(count: 0, on: .main).isEmpty) }

    @Test func landscapeIsMainBesideRows() {
        #expect(Tiling.frames(count: 3, on: .main) == [rect(0, 33, 756, 879), rect(756, 33, 756, 440), rect(756, 473, 756, 439)])
        #expect(Tiling.frames(count: 2, on: .main, ratio: 0.75)[0].width == 1134)
    }

    @Test func largeDisplaysGetThreeColumnsFirst() {
        #expect(Tiling.frames(count: 2, on: .ultrawide).map(\.width) == [2560, 2560])
        #expect(Tiling.frames(count: 3, on: .ultrawide).map(\.minX) == [0, 1707, 3413])
        #expect(Tiling.frames(count: 3, on: .right).allSatisfy { $0.height == 1415 })
        // Then the second and third column fill up in turn.
        let six = Tiling.frames(count: 6, on: .ultrawide)
        #expect(six.map(\.minX) == [0, 1707, 3413, 1707, 3413, 1707])
        #expect(zip(six, [1415, 472, 707, 472, 707, 472]).allSatisfy { abs($0.height - $1) <= 1 })
    }

    @Test func aWindowThatNeedsMoreGetsItFromItsNeighbours() {
        let big = CGSize(width: 938, height: 684)
        // As main, and beside it.
        #expect(Tiling.frames(count: 2, on: .main, least: [big, .zero]).map(\.width) == [938, 574])
        #expect(Tiling.frames(count: 2, on: .main, least: [.zero, big]).map(\.minX) == [0, 574])
        // In the second column, above another window.
        let three = Tiling.frames(count: 3, on: .main, least: [.zero, CGSize(width: 0, height: 600), .zero])
        #expect(three.map(\.height) == [879, 600, 279])
        #expect(three[2].minY == three[1].maxY)
    }

    @Test(arguments: Display.all + [.standing, .ultrawide], 2...7)
    func withoutEnoughRoomWindowsOverlapInside(display: Display, count: Int) {
        let least = CGSize(width: 938, height: 684)
        let frames = Tiling.frames(count: count, on: display, least: Array(repeating: least, count: count))
        #expect(frames.allSatisfy { display.visible.contains($0) && $0.width >= least.width - 1 && $0.height >= least.height - 1 })
        #expect(Set(frames.map { "\($0.origin)" }).count == count)
    }

    @Test func aWindowLargerThanTheDisplayGetsAllOfIt() {
        #expect(Tiling.frames(count: 1, on: .main, least: [CGSize(width: 9000, height: 9000)]) == [Display.main.visible])
    }

    @Test func standingIsTheSameOnItsSide() {
        #expect(Tiling.frames(count: 2, on: .standing)[0].height == 948)
        #expect(Tiling.frames(count: 3, on: .standing).allSatisfy { $0.width == 1080 })
        let five = Tiling.frames(count: 5, on: .standing)
        #expect(five.map(\.minY) == [-375, 257, 888, 257, 888])
        #expect(five.map(\.width) == [1080, 540, 540, 540, 540])
    }

    @Test(arguments: [Display.main, .ultrawide, .standing], 4...8)
    func aNewWindowSendsNoneToAnotherLane(display: Display, count: Int) {
        let before = Tiling.frames(count: count - 1, on: display), after = Tiling.frames(count: count, on: display)
        for (a, b) in zip(before, after) { #expect(display.isStanding ? a.minY == b.minY : a.minX == b.minX) }
    }
}

@Suite struct TileOrderTests {
    private func order(_ order: inout TileOrder, _ windows: [CGWindowID]) -> [CGWindowID] {
        order.layout(windows, on: .main).map(\.id)
    }

    @Test func newWindowsJoinAtTheEnd() {
        var o = TileOrder()
        #expect(order(&o, [3, 1]) == [3, 1])
        #expect(order(&o, [2, 1, 3]) == [3, 1, 2])
    }

    @Test func aWindowComesBackToItsPlace() {
        var o = TileOrder()
        _ = order(&o, [1, 2, 3])
        #expect(order(&o, [1, 3]) == [1, 3])
        #expect(order(&o, [9, 8]) == [9, 8])  // another Space
        #expect(order(&o, [3, 2, 1]) == [1, 2, 3])
    }

    @Test func mainSwapAndRemove() {
        var o = TileOrder()
        _ = order(&o, [1, 2, 3])
        o.makeMain(3, among: [1, 2, 3])
        #expect(o.ids == [3, 1, 2])
        o.swap(3, 2)
        #expect(o.ids == [2, 1, 3])
        o.remove(1)
        #expect(o.ids == [2, 3])
        o.makeMain(7, among: [])
        o.swap(7, 2)
        #expect(o.ids == [2, 3])
    }

    @Test func anotherTabTakesThePlace() {
        var o = TileOrder()
        _ = order(&o, [1, 2, 3])
        o.fill(2, among: [1, 2, 3])
        let first = o.replace(2, with: 9, evenIfPlaced: false)
        #expect(first)
        #expect(o.ids == [1, 9, 3])
        #expect(o.filling == [9])
        // Both have a place: after a change of Space they keep it, as merged tabs they share one.
        let otherSpace = o.replace(1, with: 3, evenIfPlaced: false)
        let merged = o.replace(1, with: 3, evenIfPlaced: true)
        #expect(!otherSpace && merged)
        #expect(o.ids == [3, 9])
    }

    @Test func fillingLeavesTheOthersInPlace() {
        var o = TileOrder()
        let before = o.layout([1, 2, 3], on: .main)
        o.fill(2, among: [1, 2, 3])
        let after = o.layout([1, 2, 3], on: .main)
        #expect(after[1].frame == Display.main.visible)
        #expect(after[0].frame == before[0].frame && after[2].frame == before[2].frame)
    }

    @Test func fillingOnOneSpaceLeavesTheOther() {
        var o = TileOrder()
        _ = order(&o, [1, 2, 3, 4])
        o.fill(1, among: [1, 2])
        o.fill(3, among: [3, 4])
        o.makeMain(4, among: [3, 4])
        #expect(o.filling == [1])
        o.restore(1)
        #expect(o.filling.isEmpty)
    }

    @Test func resizingStopsAtTheLimits() {
        var o = TileOrder()
        o.resize(by: 0.05, count: 2, on: .main)
        #expect(abs(o.ratio! - 0.55) < 0.001)
        for _ in 1...9 { o.resize(by: 0.05, count: 2, on: .main) }
        #expect(o.ratio == 0.75)
        for _ in 1...20 { o.resize(by: -0.05, count: 2, on: .main) }
        #expect(o.ratio == 0.25)
    }
}
