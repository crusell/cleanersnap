import CoreGraphics
import SnapCore
import Testing

@Test func closeFramesAllowTwoPointsOnEveryEdge() {
    let r = rect(10, 10, 100, 100)
    #expect(r.isClose(to: rect(12, 8, 98, 102)))
    #expect(!r.isClose(to: rect(13, 10, 97, 100)))
    #expect(!r.isClose(to: rect(10, 10, 103, 100)))
    #expect(!r.isClose(to: rect(10, 10, 100, 103)))
}

@Suite struct IndexHoldingTests {
    let displays: [Display] = [.main, .right, .left]

    @Test func largestPartWins() {
        #expect(displays.index(holding: rect(1000, 100, 1000, 500)) == 0)
        #expect(displays.index(holding: rect(1100, 100, 1000, 500)) == 1)
        #expect(displays.index(holding: rect(-900, 100, 1000, 500)) == 2)
    }

    @Test func nearestWhenOnNone() {
        #expect(displays.index(holding: rect(5000, 100, 500, 500)) == 1)
        #expect(displays.index(holding: rect(-5000, 100, 500, 500)) == 2)
        #expect(displays.index(holding: rect(600, 1200, 200, 200)) == 0)
        #expect([Display]().index(holding: rect(0, 0, 10, 10)) == nil)
    }
}
