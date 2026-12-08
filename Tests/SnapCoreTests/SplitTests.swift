@testable import SnapCore
import Testing

@Suite struct SplitTests {
    @Test(arguments: [
        ([50, 50], 0, 60, [60, 40]), ([50, 50], 1, 30, [70, 30]), ([50, 50], 0, 99, [90, 10]), ([50, 50], 1, -5, [90, 10]),
        // The centre takes from both sides alike, a side takes from the centre first.
        ([33, 34, 33], 1, 50, [25, 50, 25]), ([20, 50, 30], 1, 60, [15, 60, 25]), ([10, 50, 40], 1, 70, [10, 70, 20]),
        ([33, 34, 33], 0, 20, [20, 47, 33]), ([20, 47, 33], 2, 30, [20, 50, 30]), ([33, 34, 33], 2, 70, [20, 10, 70]),
        ([33, 34, 33], 0, 100, [80, 10, 10]),
    ])
    func settingOnePartBalances(parts: [Int], i: Int, value: Int, expected: [Int]) {
        var split = Split(parts, count: parts.count)!
        split.set(i, to: value)
        #expect(split.parts == expected)
    }

    @Test(arguments: [(0, 25, [25, 42, 33]), (0, 90, [57, 10, 33]), (1, 75, [33, 42, 25]), (1, 0, [33, 10, 57])])
    func aDividerChangesThePartsBesideIt(i: Int, percent: Int, expected: [Int]) {
        var split = Split.thirds
        split.moveDivider(i, to: percent)
        #expect(split.parts == expected)
    }

    @Test func alwaysUsable() {
        for count in 2...3 {
            for i in 0..<count {
                for a in stride(from: -10, to: 110, by: 7) {
                    for b in -10...110 {
                        var split = count == 2 ? Split.halves : .thirds
                        split.set(0, to: a)
                        split.set(i, to: b)
                        #expect(Split(split.parts, count: count) != nil)
                    }
                }
            }
        }
    }
}
