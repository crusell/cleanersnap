import CoreGraphics
import SnapCore
import Testing

@Suite struct RestoreTableTests {
    let free = rect(100, 100, 600, 400)
    let left = rect(0, 33, 756, 879)
    let right = rect(756, 33, 756, 879)

    @Test func snappingTwiceKeepsTheFirstFrame() {
        var table = RestoreTable<Int>()
        table.record(1, pid: 10, from: free, to: left)
        table.record(1, pid: 10, from: left.offsetBy(dx: 1, dy: 0), to: right)
        #expect(table.earlier(for: 1) == free)
        #expect(table.earlier(for: 1, at: right) == free)
        #expect(table.earlier(for: 1, at: left) == nil)
    }

    @Test func movingASnappedWindowByHandStartsOver() {
        var table = RestoreTable<Int>()
        table.record(1, pid: 10, from: free, to: left)
        let moved = left.offsetBy(dx: 50, dy: 0)
        table.record(1, pid: 10, from: moved, to: right)
        #expect(table.earlier(for: 1) == moved)
    }

    @Test func keepsTheFiftyNewest() {
        var table = RestoreTable<Int>()
        for i in 1...50 { table.record(i, pid: 10, from: free, to: left) }
        table.record(1, pid: 10, from: left, to: right)   // now the newest
        table.record(51, pid: 10, from: free, to: left)
        #expect(table.earlier(for: 1) == free)
        #expect(table.earlier(for: 2) == nil)
        #expect(table.earlier(for: 3) == free)
    }

    @Test func removal() {
        var table = RestoreTable<Int>()
        table.record(1, pid: 10, from: free, to: left)
        table.record(2, pid: 10, from: free, to: left)
        table.record(3, pid: 20, from: free, to: left)
        table.remove(1)
        #expect(table.earlier(for: 1) == nil)
        #expect(table.hasEntries(pid: 10))
        table.removeAll(pid: 10)
        #expect(!table.hasEntries(pid: 10))
        #expect(table.earlier(for: 3) == free)
    }
}
