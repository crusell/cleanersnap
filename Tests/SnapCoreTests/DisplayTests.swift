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
