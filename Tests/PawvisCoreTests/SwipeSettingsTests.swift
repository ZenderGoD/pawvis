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
        XCTAssertEqual(s.action(fingers: .four, direction: .up)?.kind, .missionControl)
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
}
