import CoreGraphics
import SnapCore
import Testing

/// A mouse, one window and WindowServer. Answers wait until the test asks for them.
private struct Desk {
    var tracker = DragTracker()
    var displays: [Display] = [.main]
    /// nil: the mouse button goes down on something that is not a window.
    var window: DragWindow? = DragWindow(id: 7, pid: 10, frame: rect(400, 300, 600, 400), isSnapped: false)
    /// Questions and timers not answered yet.
    var waiting: [DragTracker.Effect] = []
    /// Everything that is not a question or a timer.
    var done: [DragTracker.Effect] = []
    var looks = 0

    /// Where the pointer holds the title bar.
    static let grab = CGPoint(x: 700, y: 310)

    mutating func take(_ effects: [DragTracker.Effect]) {
        for effect in effects {
            switch effect {
            case .look: looks += 1; fallthrough
            case .find, .rest, .dwell: waiting.append(effect)
            default: done.append(effect)
            }
        }
    }

    mutating func down(_ p: CGPoint = grab) { take(tracker.down(p)) }
    mutating func drag(_ x: CGFloat, _ y: CGFloat, option: Bool = false) { take(tracker.dragged(CGPoint(x: x, y: y), option: option)) }
    mutating func up(_ x: CGFloat, _ y: CGFloat, option: Bool = false) { take(tracker.up(CGPoint(x: x, y: y), option: option)) }
    mutating func moveWindow(_ dx: CGFloat, _ dy: CGFloat) { window!.frame = window!.frame.offsetBy(dx: dx, dy: dy) }

    /// Answers the oldest question; the window is seen as it is now.
    mutating func answer() {
        let i = waiting.firstIndex { if case .dwell = $0 { false } else { true } }
        guard let i else { return }
        switch waiting.remove(at: i) {
        case .find(_, let gesture): take(tracker.found(window, displays: displays, gesture: gesture))
        case .look(_, let gesture): take(tracker.looked(window?.frame, displays: displays, gesture: gesture))
        case .rest(let gesture): take(tracker.rested(gesture: gesture))
        default: break
        }
    }

    /// Answers until there is nothing left but dwelling.
    mutating func answerAll() {
        for _ in 1...20 { answer() }
    }

    /// 150 ms pass.
    mutating func dwell() {
        let dwells = waiting.compactMap { if case .dwell(let id) = $0 { id } else { nil } }
        waiting.removeAll { if case .dwell = $0 { true } else { false } }
        for id in dwells { take(tracker.dwelt(id)) }
    }

    /// Drags the window from its place to the point, and the window keeps up.
    mutating func dragWindow(to x: CGFloat, _ y: CGFloat) {
        down()
        answerAll()
        moveWindow(x - Self.grab.x, y - Self.grab.y)
        drag(x, y)
        answerAll()
    }

    var shown: [SnapAction?] {
        done.compactMap {
            switch $0 {
            case .showPreview(let zone): .some(zone.action)
            case .hidePreview: .some(nil)
            default: nil
            }
        }
    }
    var commits: [SnapAction] { done.compactMap { if case .commit(let zone, _) = $0 { zone.action } else { nil } } }
    var restores: [CGFloat] { done.compactMap { if case .restoreSize(_, let x, _) = $0 { x } else { nil } } }
}

@Suite struct DragTrackerTests {
    // MARK: Plain drags

    @Test(arguments: [
        (0, 500, .leftHalf), (1511, 500, .rightHalf), (700, 0, .maximise),
        (0, 0, .topLeft), (1511, 0, .topRight), (0, 981, .bottomLeft), (1511, 981, .bottomRight),
        (200, 981, .leftThird), (756, 981, .centreThird), (1300, 981, .rightThird),
    ] as [(CGFloat, CGFloat, SnapAction)])
    func titleBarDragToEachZone(x: CGFloat, y: CGFloat, action: SnapAction) {
        var desk = Desk()
        let start = desk.window!
        desk.dragWindow(to: x, y)
        #expect(desk.shown == [action])
        desk.up(x, y)
        #expect(desk.done.suffix(2) == [.hidePreview, .commit(Zone(action: action, display: .main, needsDwell: false), start)])
        #expect(desk.waiting.isEmpty)
    }

    @Test func previewFollowsThePointerWithoutLookingAgain() {
        var desk = Desk()
        desk.dragWindow(to: 0, 500)
        desk.drag(0, 600)
        desk.drag(0, 50)
        desk.drag(200, 0)
        desk.drag(200, 200)
        desk.drag(0, 200)
        #expect(desk.shown == [.leftHalf, .topLeft, .maximise, nil, .leftHalf])
        #expect(desk.looks == 1)
    }

    @Test func releaseOutsideAZoneDoesNothing() {
        var desk = Desk()
        desk.dragWindow(to: 0, 500)
        desk.drag(300, 500)
        desk.up(300, 500)
        #expect(desk.shown == [.leftHalf, nil])
        #expect(desk.commits.isEmpty)
    }

    @Test func noLooksAwayFromTheEdges() {
        var desk = Desk()
        desk.dragWindow(to: 800, 500)
        desk.up(800, 500)
        #expect(desk.looks == 0)
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
    }

    @Test func aClickInAZoneIsNotADrag() {
        var desk = Desk()
        desk.down(CGPoint(x: 700, y: 2))
        desk.answerAll()
        desk.moveWindow(3, 0)
        desk.drag(703, 2)
        desk.up(703, 2)
        #expect(desk.looks == 0 && desk.done.isEmpty && desk.waiting.isEmpty)
    }

    // MARK: Windows that do not follow the pointer exactly

    /// The window stops under the menu bar while the pointer goes on, here after almost no movement.
    @Test func topEdgeClamp() {
        var desk = Desk()
        desk.window!.frame = rect(400, 36, 600, 400)
        desk.down(CGPoint(x: 700, y: 46))
        desk.answerAll()
        desk.moveWindow(0, -3)
        desk.drag(700, 0)
        desk.answerAll()
        #expect(desk.shown == [.maximise])
        desk.up(700, 0)
        #expect(desk.commits == [.maximise])
    }

    @Test func laggingWindowIsLookedAtAgain() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.answer()
        #expect(desk.waiting == [.rest(gesture: 1)])
        // The pointer now stands still, so no event helps.
        desk.moveWindow(-100, 30)
        desk.answerAll()
        #expect(desk.shown == [.leftHalf])
    }

    @Test func onlyOneLookAtATimeAndARestBetweenThem() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        for y in 500..<520 { desk.drag(0, CGFloat(y)) }
        #expect(desk.looks == 1)
        desk.answer()
        for y in 520..<540 { desk.drag(0, CGFloat(y)) }
        #expect(desk.looks == 1)
        desk.answer()
        #expect(desk.looks == 2)
    }

    // MARK: Quick ones

    /// Everything is over before WindowServer has answered at all.
    @Test func fastFlick() {
        var desk = Desk()
        let start = desk.window!
        desk.down()
        desk.drag(300, 450)
        desk.drag(0, 500)
        desk.up(0, 500)
        desk.answer()
        desk.moveWindow(-700, 190)
        desk.answerAll()
        #expect(desk.done == [.commit(Zone(action: .leftHalf, display: .main, needsDwell: false), start)])
        #expect(desk.waiting.isEmpty)
    }

    @Test(arguments: [true, false])
    func releaseWhileLooking(answeredInTime: Bool) {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        if answeredInTime { desk.moveWindow(-700, 190) }
        desk.up(0, 500)
        desk.answer()
        #expect(desk.commits == (answeredInTime ? [.leftHalf] : []))
        if !answeredInTime { desk.moveWindow(-700, 190) }
        desk.answerAll()
        #expect(desk.commits == [.leftHalf])
        #expect(desk.shown.isEmpty)
    }

    @Test func releaseWhileUndecided() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.answer()
        desk.up(0, 500)
        desk.moveWindow(-700, 190)
        desk.answerAll()
        #expect(desk.commits == [.leftHalf])
    }

    @Test func releaseBeforeTheVerdictIsDroppedIfTheWindowNeverMoves() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.up(0, 500)
        desk.answerAll()
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
        #expect(desk.looks == 2)
        desk.moveWindow(-700, 190)
        desk.drag(0, 501)
        desk.answerAll()
        #expect(desk.done.isEmpty)
    }

    @Test func aNewDownCancelsAPendingRelease() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.up(0, 500)
        desk.down()
        desk.moveWindow(-700, 190)
        desk.answerAll()
        #expect(desk.done.isEmpty)
    }

    // MARK: Drags that are not window drags

    @Test func textSelectionStaysSilentAndStopsLooking() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(700, 981)
        desk.answerAll()
        #expect(desk.looks == 2)
        desk.up(700, 981)
        desk.answerAll()
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
    }

    @Test func resizeFromTheLeftEdge() {
        var desk = Desk()
        desk.down(CGPoint(x: 400, y: 500))
        desk.answerAll()
        desk.window!.frame = rect(0, 300, 1000, 400)
        desk.drag(0, 500)
        desk.answerAll()
        // Silent for the rest of the gesture, whatever the window does.
        desk.window!.frame = rect(0, 350, 600, 400)
        desk.drag(0, 600)
        desk.up(0, 600)
        desk.answerAll()
        #expect(desk.looks == 1)
        #expect(desk.done.isEmpty)
    }

    @Test func dragStartingOnNoWindow() {
        var desk = Desk()
        desk.window = nil
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.up(0, 500)
        #expect(desk.looks == 0 && desk.done.isEmpty && desk.waiting.isEmpty)
    }

    @Test func windowClosedDuringTheDrag() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        desk.window = nil
        desk.up(0, 500)
        desk.answerAll()
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
    }

    // MARK: Interruptions

    /// The event tap was disabled, the Space or the displays changed, or access was lost.
    @Test func resetHidesThePreviewAndEndsTheGesture() {
        var desk = Desk()
        desk.dragWindow(to: 0, 500)
        desk.take(desk.tracker.reset())
        desk.drag(0, 600)
        desk.up(0, 600)
        #expect(desk.shown == [.leftHalf, nil])
        #expect(desk.commits.isEmpty)
    }

    @Test func secondDownWithoutUp() {
        var desk = Desk()
        desk.dragWindow(to: 0, 500)
        desk.down(CGPoint(x: 50, y: 500))
        #expect(desk.shown == [.leftHalf, nil])
        desk.answerAll()
        desk.up(0, 500)
        desk.answerAll()
        #expect(desk.commits.isEmpty)
    }

    @Test func answersToAnEarlierGestureAreIgnored() {
        var desk = Desk()
        desk.down()
        desk.answerAll()
        desk.drag(0, 500)
        let late = desk.window!.frame.offsetBy(dx: -700, dy: 190)
        desk.down()
        desk.drag(0, 500)
        #expect(desk.tracker.looked(late, displays: [.main], gesture: 1).isEmpty)
        #expect(desk.tracker.found(desk.window, displays: [.main], gesture: 1).isEmpty)
        #expect(desk.tracker.rested(gesture: 1).isEmpty)
    }

    @Test func optionIsLeftToMacOS() {
        var desk = Desk()
        desk.tracker.leavesOptionToSystem = true
        desk.dragWindow(to: 0, 500)
        desk.drag(0, 501, option: true)
        desk.drag(0, 502)
        desk.up(0, 502)
        #expect(desk.shown == [.leftHalf, nil])
        #expect(desk.commits.isEmpty)

        desk = Desk()
        desk.tracker.leavesOptionToSystem = true
        desk.dragWindow(to: 0, 500)
        desk.up(0, 500, option: true)
        #expect(desk.commits.isEmpty)

        desk = Desk()
        desk.dragWindow(to: 0, 500)
        desk.up(0, 500, option: true)
        #expect(desk.commits == [.leftHalf])
    }

    @Test func pausedAsksNothing() {
        var desk = Desk()
        desk.tracker.isPaused = true
        desk.dragWindow(to: 0, 500)
        desk.up(0, 500)
        #expect(desk.waiting.isEmpty && desk.done.isEmpty && desk.looks == 0)
    }

    @Test func topEdgeLeftToSystem() {
        var desk = Desk()
        desk.tracker.leavesTopToSystem = true
        desk.dragWindow(to: 0, 500)
        desk.drag(0, 80)
        desk.drag(0, 10)
        desk.drag(700, 0)
        desk.up(700, 0)
        #expect(desk.shown == [.leftHalf, .topLeft, nil])
        #expect(desk.commits.isEmpty)
    }

    @Test func nothingSnapsOnATiledDisplay() {
        var desk = Desk()
        desk.tracker.tiled = [Display.main.id]
        desk.dragWindow(to: 0, 500)
        desk.up(0, 500)
        #expect(desk.shown.isEmpty && desk.commits.isEmpty)
    }

    // MARK: Edges between displays

    @Test func passingToAnotherDisplayShowsNothing() {
        var desk = Desk()
        desk.displays = [.main, .right]
        desk.dragWindow(to: 1510, 500)
        desk.drag(1513, 500)
        desk.drag(1700, 500)
        desk.dwell()
        desk.up(1700, 500)
        #expect(desk.done.isEmpty)
    }

    @Test func waitingAtASharedEdgeShowsThePreview() {
        var desk = Desk()
        desk.displays = [.main, .right]
        desk.dragWindow(to: 1510, 500)
        #expect(desk.shown.isEmpty)
        desk.drag(1511, 510)
        desk.dwell()
        #expect(desk.shown == [.rightHalf])
        // Along the edge there is no second wait.
        desk.drag(1511, 50)
        #expect(desk.shown == [.rightHalf, .topRight])
        desk.up(1511, 50)
        #expect(desk.commits == [.topRight])
    }

    /// Without a preview a snap there would come as a surprise.
    @Test func releaseAtASharedEdgeBeforeThePreviewDoesNotSnap() {
        var desk = Desk()
        desk.displays = [.main, .right]
        desk.dragWindow(to: 1510, 500)
        desk.up(1510, 500)
        desk.dwell()
        #expect(desk.done.isEmpty)
    }

    @Test func anOldWaitDoesNotCountForTheNextZone() {
        var desk = Desk()
        desk.displays = [.main, .right]
        desk.dragWindow(to: 1510, 500)
        let first = desk.waiting
        desk.drag(1513, 500)
        guard case .dwell(let id)? = first.first else { Issue.record("no dwell"); return }
        #expect(desk.tracker.dwelt(id).isEmpty)
        desk.dwell()
        #expect(desk.shown == [.leftHalf])
    }

    // MARK: Dragging a snapped window away

    private var snapped: Desk {
        var desk = Desk()
        desk.window = DragWindow(id: 7, pid: 10, frame: rect(0, 33, 1512, 879), isSnapped: true)
        return desk
    }

    /// The size changes in the middle of the drag because CleanerSnap changes it.
    @Test func ownResizeIsNotAUserResize() {
        var desk = snapped
        desk.down(CGPoint(x: 756, y: 45))
        desk.answerAll()
        desk.moveWindow(0, 6)
        desk.drag(756, 51)
        desk.answerAll()
        #expect(desk.restores == [756])
        desk.window!.frame = rect(456, 39, 600, 400)
        desk.drag(400, 300)
        desk.drag(0, 500)
        desk.answerAll()
        #expect(desk.shown == [.leftHalf])
        desk.up(0, 500)
        desk.answerAll()
        #expect(desk.commits == [.leftHalf])
        #expect(desk.restores == [756])
    }

    /// It may have been larger on another display.
    @Test func restoredSizeIsLimitedToTheDisplayUnderThePointer() {
        for (x, display) in [(756, .main), (1600, .right)] as [(CGFloat, Display)] {
            var desk = snapped
            let start = desk.window!
            desk.displays = [.main, .right]
            desk.down(CGPoint(x: 756, y: 45))
            desk.answerAll()
            desk.moveWindow(x - 756, 255)
            desk.drag(x, 300)
            desk.answerAll()
            #expect(desk.done == [.restoreSize(start, grabbedAt: 756, limit: display.visible.size)])
        }
    }

    @Test func quickDragAwayStillRestoresTheSize() {
        var desk = snapped
        desk.down(CGPoint(x: 756, y: 45))
        desk.drag(700, 300)
        desk.up(700, 300)
        desk.answer()
        desk.moveWindow(-56, 255)
        desk.answerAll()
        #expect(desk.restores == [756])
        #expect(desk.commits.isEmpty && desk.waiting.isEmpty)
    }

    /// It is about to get another size anyway.
    @Test func flickFromOneSnapToAnother() {
        var desk = snapped
        desk.down(CGPoint(x: 756, y: 45))
        desk.drag(0, 500)
        desk.up(0, 500)
        desk.answer()
        desk.moveWindow(-756, 455)
        desk.answerAll()
        #expect(desk.restores.isEmpty)
        #expect(desk.commits == [.leftHalf])
    }

    @Test func resizingASnappedWindowDoesNotRestoreIt() {
        var desk = snapped
        desk.down(CGPoint(x: 1511, y: 500))
        desk.answerAll()
        desk.window!.frame.size.width = 1400
        desk.drag(1399, 500)
        desk.answerAll()
        desk.drag(1300, 500)
        desk.up(1300, 500)
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
    }

    @Test func selectingTextInASnappedWindowStopsLooking() {
        var desk = snapped
        desk.down()
        desk.answerAll()
        for x in 0..<100 {
            desk.drag(710 + CGFloat(x), 400)
            desk.answerAll()
        }
        #expect(desk.looks == 10)
        desk.up(900, 400)
        #expect(desk.done.isEmpty && desk.waiting.isEmpty)
    }
}
