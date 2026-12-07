import CoreGraphics
import SnapCore
import Testing

@Suite struct DestinationTests {
    let free = rect(100, 100, 600, 400)

    func destination(_ action: SnapAction, at frame: CGRect, snappedTo: CGRect? = nil, earlier: CGRect? = nil,
                     on displays: [Display] = [.main, .right]) -> (rect: CGRect, display: Display)? {
        Targets.destination(for: action, frame: frame, snappedTo: snappedTo, earlier: earlier, displays: displays)
    }

    @Test func positionsUseTheWindowsOwnDisplay() {
        #expect(destination(.leftHalf, at: free)?.rect == rect(0, 33, 756, 879))
        let right = destination(.maximise, at: rect(2000, 100, 600, 400))
        #expect(right?.rect == Display.right.visible && right?.display == .right)
    }

    @Test func cyclingGoesByTheTargetNotTheFrame() {
        let half = rect(0, 33, 756, 879)
        #expect(destination(.leftHalf, at: rect(0, 33, 900, 879), snappedTo: half)?.rect.width == 1008)
        #expect(destination(.leftHalf, at: rect(0, 33, 900, 879))?.rect.width == 756)
    }

    @Test func restore() {
        #expect(destination(.restore, at: rect(0, 33, 756, 879), earlier: free)?.rect == free)
        #expect(destination(.restore, at: free) == nil)
    }

    /// The window came from a display that has been unplugged since.
    @Test func restoreStaysOnScreen() throws {
        let gone = try #require(destination(.restore, at: free, earlier: rect(3000, 900, 2000, 1200), on: [.main]))
        #expect(Display.main.visible.contains(gone.rect) && gone.display == .main)
    }

    @Test func nextDisplay() {
        let there = destination(.nextDisplay, at: rect(0, 33, 756, 879))
        #expect(there?.rect == rect(1512, 25, 1280, 1415) && there?.display == .right)
        #expect(destination(.nextDisplay, at: rect(1512, 25, 1280, 1415))?.rect == rect(0, 33, 756, 879))
        #expect(destination(.nextDisplay, at: free, on: [.main]) == nil)
    }

    /// A minimum width of 900 must not turn the left half into something wider on the next display.
    @Test func nextDisplayKeepsTheSnap() {
        #expect(destination(.nextDisplay, at: rect(0, 33, 900, 879), snappedTo: rect(0, 33, 756, 879))?.rect
            == rect(1512, 25, 1280, 1415))
    }

    @Test func centreKeepsTheSize() {
        #expect(destination(.centre, at: free)?.rect == rect(456, 273, 600, 400))
    }

    @Test func noDisplays() {
        #expect(destination(.leftHalf, at: free, on: []) == nil)
    }
}
