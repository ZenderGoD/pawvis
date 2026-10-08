import XCTest
@testable import PawvisCore

/// Upstream Pawvis's click, restored: hand open, dip the index finger to
/// click, dip the pinky to right-click — posted at once, no holding.
final class DipClickTests: XCTestCase {
    private var engine: GestureEngine!
    private var t: TimeInterval = 0

    override func setUp() {
        engine = GestureEngine(config: .default)
        t = 0
    }

    @discardableResult
    private func feed(_ hand: Hand, frames: Int = 1) -> [GestureEvent] {
        var out: [GestureEvent] = []
        for _ in 0..<frames {
            t += 1.0 / 30
            out += engine.process(HandFrame(time: t, hands: [hand])).events
        }
        return out
    }

    private func downs(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonDown(let b, _, _) = $0 { return b } else { return nil } }
    }
    private func ups(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonUp(let b, _, _) = $0 { return b } else { return nil } }
    }

    private func armOpen() { feed(SyntheticHand.openRelaxed(), frames: 10) }

    func testDefaultsAreUpstreams() {
        let c = GestureConfig.default
        XCTAssertEqual(c.rightClickFinger, .little)
        XCTAssertEqual(c.pressAnnounceDelay, 0, "the down is posted at once, as upstream")
        XCTAssertEqual(c.dipSensitivity, 0.45, accuracy: 1e-9)
    }

    func testIndexDipClicksWhileHeldAndReleasesOnLift() {
        armOpen()
        let down = feed(SyntheticHand.mouseTap(indexDown: true), frames: 8)
        XCTAssertEqual(downs(down), [.left], "the down lands while the finger is still dipped")
        XCTAssertEqual(ups(down), [])
        let up = feed(SyntheticHand.openRelaxed(), frames: 8)
        XCTAssertEqual(ups(up), [.left])
    }

    func testAQuickDipClicks() {
        armOpen()
        let e = feed(SyntheticHand.mouseTap(indexDown: true), frames: 5)
            + feed(SyntheticHand.openRelaxed(), frames: 8)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [.left])
    }

    func testPinkyDipRightClicks() {
        armOpen()
        let e = feed(SyntheticHand.fingerDip(.little), frames: 8)
            + feed(SyntheticHand.openRelaxed(), frames: 8)
        XCTAssertEqual(downs(e), [.right])
        XCTAssertEqual(ups(e), [.right])
    }

    func testThumbPinkyPinchIsTheSwitcherNotARightClick() {
        armOpen()
        let e = feed(SyntheticHand.pinchFinger(.little, gap: 0.04), frames: 14)
            + feed(SyntheticHand.openRelaxed(), frames: 10)
        XCTAssertEqual(downs(e), [], "a thumb on the pinky is the app switcher")
        XCTAssertTrue(e.contains(.appSwitcher(.begin)))
    }

    func testOpenHandWithoutDipsNeverClicks() {
        armOpen()
        var e: [GestureEvent] = []
        for i in 0..<30 {
            e += feed(SyntheticHand.openRelaxed(wrist: Vec2(0.4 + Double(i) * 0.005, 0.7)))
        }
        XCTAssertEqual(downs(e), [])
    }

    func testAPointingHandLetsGoSoItCannotStrayClick() {
        // Upstream's rule: three or more fingers curled lets go of control, so
        // a pointing hand (only the index up) can never click by accident.
        armOpen()
        let e = feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 20)
        let (_, overlay) = engine.process(HandFrame(time: t + 1.0 / 30, hands: [SyntheticHand.pointingAsSeenByWebcam()]))
        XCTAssertFalse(overlay.armed)
        XCTAssertEqual(downs(e), [])
    }

    func testAPointingHandDoesNotTakeControl() {
        let e = feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 20)
        XCTAssertTrue(e.allSatisfy { if case .move = $0 { return false } else { return true } },
                      "only an open hand takes control, as upstream")
    }

    func testNoClickInTheFirstMomentAfterTakingControl() {
        // Fingers are still unfolding as the hand opens: a dip read in the
        // first 0.3 s is the hand opening, not a click.
        feed(SyntheticHand.fist(), frames: 6)
        var armed = false
        for _ in 0..<30 where !armed { // open until control is taken
            t += 1.0 / 30
            armed = engine.process(HandFrame(time: t, hands: [SyntheticHand.openRelaxed()])).overlay.armed
        }
        XCTAssertTrue(armed)
        let early = feed(SyntheticHand.mouseTap(indexDown: true), frames: 4)
        XCTAssertEqual(downs(early), [])
    }

    func testNoClickWhileTheHandMovesFast() {
        armOpen()
        var e: [GestureEvent] = []
        for i in 0..<6 { // a fast sweep (≈0.9 camera widths/s, like a flick) with the index dipped
            e += feed(SyntheticHand.mouseTap(indexDown: true, wrist: Vec2(0.5 + Double(i) * 0.03, 0.7)))
        }
        XCTAssertEqual(downs(e), [])
    }
}
