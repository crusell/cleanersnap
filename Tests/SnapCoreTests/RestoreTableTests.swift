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

    /// The app changes the size once more after the snap was recorded.
    @Test func settlingLateKeepsTheFirstFrame() {
        var table = RestoreTable<Int>()
        table.record(1, pid: 10, from: free, to: left)
        table.record(1, pid: 10, from: left, to: right)
        table.settle(1, at: rect(762, 33, 750, 879))
        table.settle(1, at: rect(772, 33, 740, 870))
        #expect(table.earlier(for: 1, at: right) == nil)
        table.record(1, pid: 10, from: rect(772, 33, 740, 870), to: left)
        #expect(table.earlier(for: 1) == free)
    }

    /// Minimum width 900 (half and third look the same), size steps, and a fixed size.
    @Test(arguments: [
        { CGSize(width: max(900, $0.width), height: $0.height) },
        { CGSize(width: ($0.width / 25).rounded(.down) * 25, height: ($0.height / 30).rounded(.down) * 30) },
        { _ in CGSize(width: 300, height: 200) },
    ] as [@Sendable (CGSize) -> CGSize], [SnapAction.leftHalf, .rightHalf])
    func halvesCycleForWindowsThatRefuseTheSize(taken: @Sendable (CGSize) -> CGSize, action: SnapAction) throws {
        var table = RestoreTable<Int>()
        var frame = free
        var widths: [CGFloat] = []
        for _ in 1...4 {
            let current = table.target(for: 1, at: frame) ?? frame
            let target = try #require(Targets.cycle(current: current, action: action, display: .main))
            table.record(1, pid: 10, from: frame, to: target)
            frame = Placement.resolve(actual: taken(target.size), target: target, display: .main)
            table.settle(1, at: frame)
            widths.append(target.width)
        }
        #expect(widths == [756, 1008, 504, 756])
        #expect(table.earlier(for: 1, at: frame) == free)
        #expect(table.target(for: 1, at: free) == nil)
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
        #expect(table.snapped.contains { $0.pid == 10 })
        table.removeAll(pid: 10)
        #expect(!table.snapped.contains { $0.pid == 10 })
        #expect(table.earlier(for: 3) == free)
    }

    @Test func findsTheWindowsSnappedAtAFrame() {
        var table = RestoreTable<Int>()
        table.record(1, pid: 10, from: free, to: left)
        table.record(2, pid: 10, from: free, to: left)
        table.record(3, pid: 10, from: free, to: right)
        table.record(4, pid: 11, from: free, to: left)
        table.settle(2, at: right)
        #expect(table.windows(pid: 10, snappedAt: left) == [1])
        #expect(table.windows(pid: 10, snappedAt: right) == [2, 3])
        #expect(table.windows(pid: 11, snappedAt: right).isEmpty)
    }
}
