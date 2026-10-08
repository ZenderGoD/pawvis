import XCTest
@testable import PawvisCore

final class SwipeSettingsTests: XCTestCase {
    func testDefaultsMatchTrackpad() {
        let s = SwipeSettings()
        XCTAssertEqual(s.action(fingers: .three, direction: .right)?.kind, .browserBack)
        XCTAssertEqual(s.action(fingers: .three, direction: .left)?.kind, .browserForward)
        XCTAssertEqual(s.action(fingers: .three, direction: .up)?.kind, .missionControl)
        XCTAssertEqual(s.action(fingers: .three, direction: .down)?.kind, .appWindows)
        XCTAssertEqual(s.action(fingers: .four, direction: .left)?.kind, .desktopRight)
        XCTAssertEqual(s.action(fingers: .four, direction: .right)?.kind, .desktopLeft)
        XCTAssertNil(s.action(fingers: .four, direction: .up), "four-finger swipe up is off by default")
        XCTAssertEqual(s.action(fingers: .four, direction: .down)?.kind, .showDesktop)
    }

    func testRoundTripAndUnassign() throws {
        var s = SwipeSettings()
        s.setAction(nil, fingers: .three, direction: .up)
        s.setAction(GestureAction(kind: .playPause), fingers: .four, direction: .down)
        let back = try JSONDecoder().decode(SwipeSettings.self, from: JSONEncoder().encode(s))
        XCTAssertNil(back.action(fingers: .three, direction: .up))
        XCTAssertEqual(back.action(fingers: .four, direction: .down)?.kind, .playPause)
    }

    func testMissingSettingsDecodeToDefaults() throws {
        let s = try JSONDecoder().decode(PawvisSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(s.swipes, SwipeSettings())
    }

    func testOppositeSwipeClosesWhatTheLastOneOpened() {
        var undo = SwipeUndo()
        let s = SwipeSettings()
        let up = undo.resolve(fingers: .four, direction: .up,
                              mapped: GestureAction(kind: .missionControl), at: 0)
        XCTAssertEqual(up?.kind, .missionControl)
        let down = undo.resolve(fingers: .four, direction: .down,
                                mapped: s.action(fingers: .four, direction: .down), at: 2)
        XCTAssertEqual(down?.kind, .pressEscape, "swipe down closes Mission Control")
        let downAgain = undo.resolve(fingers: .four, direction: .down,
                                     mapped: s.action(fingers: .four, direction: .down), at: 4)
        XCTAssertEqual(downAgain?.kind, .showDesktop, "with nothing open, down does its own job")
        let upAfterDesktop = undo.resolve(fingers: .four, direction: .up,
                                          mapped: s.action(fingers: .four, direction: .up), at: 5)
        // (Four-up is unassigned by default, yet still undoes Show Desktop.)
        XCTAssertEqual(upAfterDesktop?.kind, .showDesktop, "up toggles Show Desktop back")
    }

    func testUndoExpiresAndIgnoresOtherFingerCounts() {
        var undo = SwipeUndo()
        _ = undo.resolve(fingers: .four, direction: .up, mapped: GestureAction(kind: .missionControl), at: 0)
        XCTAssertEqual(undo.resolve(fingers: .three, direction: .down,
                                    mapped: GestureAction(kind: .appWindows), at: 1)?.kind, .appWindows)
        var late = SwipeUndo()
        _ = late.resolve(fingers: .four, direction: .up, mapped: GestureAction(kind: .missionControl), at: 0)
        XCTAssertEqual(late.resolve(fingers: .four, direction: .down,
                                    mapped: GestureAction(kind: .showDesktop), at: 60)?.kind, .showDesktop)
    }
}
