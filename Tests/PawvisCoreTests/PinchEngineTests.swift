import XCTest
@testable import PawvisCore

/// Drives the engine with the pinch scheme's synthetic hands at 30 fps.
final class PinchEngineTests: XCTestCase {
    private var engine: GestureEngine!
    private var t: TimeInterval = 0

    override func setUp() {
        engine = GestureEngine(config: .default)
        t = 0
    }

    @discardableResult
    private func feed(_ hand: Hand?, frames: Int = 1) -> [GestureEvent] {
        var out: [GestureEvent] = []
        for _ in 0..<frames {
            t += 1.0 / 30
            out += engine.process(HandFrame(time: t, hands: hand.map { [$0] } ?? [])).events
        }
        return out
    }

    private func arm() { feed(SyntheticHand.openRelaxed(), frames: 6) } // upstream: an open hand takes control

    private func downs(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonDown(let b, _, _) = $0 { return b } else { return nil } }
    }
    private func ups(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonUp(let b, _, _) = $0 { return b } else { return nil } }
    }
    private func lastMove(_ e: [GestureEvent]) -> Vec2? {
        e.reversed().lazy.compactMap { if case .move(let p) = $0 { return p } else { return nil } }.first
    }

    func testDefaults() {
        let c = GestureConfig.default
        XCTAssertEqual(c.controlTrigger, .pointer)
        XCTAssertEqual(c.pointerSource, .palmCenter)
        XCTAssertEqual(c.rightClickFinger, .little, "upstream's pinky dip")
        XCTAssertEqual(c.scrollAxes, .both)
        XCTAssertEqual(c.engageRatio, c.pinchEngageRatio)
    }







    func testCursorFollowsIndexTip() {
        // Camera space is mirrored onto the screen: wrist right → cursor left.
        arm()
        let a = lastMove(feed(SyntheticHand.openRelaxed(wrist: Vec2(0.4, 0.7)), frames: 15))!
        let b = lastMove(feed(SyntheticHand.openRelaxed(wrist: Vec2(0.6, 0.7)), frames: 15))!
        XCTAssertLessThan(b.x, a.x)
    }





    func testForceReleaseWithUnannouncedPressSendsNothing() {
        arm()
        // Press begun (~frame 9) but not yet announced (needs 0.3 s more).
        feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 11)
        XCTAssertEqual(engine.forceRelease(at: t), [])
    }

    private func swipes(_ e: [GestureEvent]) -> [String] {
        e.compactMap { if case .swipe(let n, let d) = $0 { return "\(n.rawValue)\(d.rawValue)" } else { return nil } }
    }

    func testThreeFingerPoseIsTheRightClickNotASwipe() {
        // Index, middle and ring up with the pinky down is upstream's pinky
        // dip: it right-clicks, and so can't also be a swipe pose.
        feed(SyntheticHand.openRelaxed(), frames: 10)
        var e = feed(SyntheticHand.swipePose(.three), frames: 12)
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.three, wrist: Vec2(0.5 - Double(i) * 0.03, 0.7)))
        }
        XCTAssertEqual(swipes(e), [])
        XCTAssertEqual(downs(e), [.right])
    }

    func testFourFingerFlickUp() {
        arm()
        var e = feed(SyntheticHand.swipePose(.four), frames: 12) // settle
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.5, 0.7 - Double(i) * 0.03)))
        }
        XCTAssertEqual(swipes(e), ["4up"])
    }

    func testCrissCrossWaveDoesNotSwipe() {
        // Two splayed open hands trading sides: the tracking-off wave, never swipes.
        var e: [GestureEvent] = []
        for i in 0..<30 {
            let x = 0.3 + 0.4 * Double(i % 15) / 14
            t += 1.0 / 30
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.openSplayed(wrist: Vec2(x, 0.7), chirality: .right),
                SyntheticHand.openSplayed(wrist: Vec2(1 - x, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertEqual(swipes(e), [])
    }

    private func switcher(_ e: [GestureEvent]) -> [AppSwitcherStep] {
        e.compactMap { if case .appSwitcher(let s) = $0 { return s } else { return nil } }
    }

    func testRingPinchLooksUpOnce() {
        arm()
        // Pinky kept up (a curled pinky would be the right-click dip).
        let e = feed(SyntheticHand.pinchFinger(.ring, gap: 0.04), frames: 16)
        XCTAssertEqual(e.filter { $0 == .lookUp }.count, 1)
        XCTAssertEqual(downs(e), [])
    }

    func testPinkyPinchSwitchesApps() {
        arm()
        var e = feed(SyntheticHand.pinching([.little], gap: 0.04), frames: 12)
        for i in 1...8 {
            // Camera x shrinking = the hand moving right on screen (mirrored).
            e += feed(SyntheticHand.pinching([.little], gap: 0.04,
                                             wrist: Vec2(0.5 - Double(i) * 0.02, 0.7)))
        }
        e += feed(SyntheticHand.pointing(wrist: Vec2(0.34, 0.7)), frames: 12)
        let steps = switcher(e)
        XCTAssertEqual(steps.first, .begin)
        XCTAssertTrue(steps.contains(.next))
        XCTAssertEqual(steps.last, .commit)
        XCTAssertEqual(downs(e), [])
    }

    func testForceReleaseCancelsAppSwitcher() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.04), frames: 12)
        XCTAssertEqual(switcher(engine.forceRelease(at: t)), [.cancel])
    }

    func testHandLossCancelsAppSwitcher() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.04), frames: 12)
        let e = feed(nil, frames: 15) // past the 0.30 s grace
        XCTAssertEqual(switcher(e), [.cancel])
    }

    func testTwoHandPinchSpreadZooms() {
        arm()
        var e: [GestureEvent] = []
        for i in 0..<12 {
            t += 1.0 / 30
            let spread = 0.15 + Double(i) * 0.02
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.pinching([.index], gap: 0.04, wrist: Vec2(0.5 + spread, 0.7), chirality: .right),
                SyntheticHand.pinching([.index], gap: 0.04, wrist: Vec2(0.5 - spread, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertTrue(e.contains(.zoom(.zoomIn)))
        XCTAssertEqual(downs(e), [])
    }


    func testDisablingTheSwitcherMidHoldReleasesCommand() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.04), frames: 12)
        engine.config.appSwitcherEnabled = false
        var e = feed(SyntheticHand.pinching([.little], gap: 0.04), frames: 1)
        XCTAssertEqual(switcher(e), [.cancel], "⌘ must come up when the switcher is turned off")
        e = feed(SyntheticHand.pointing(wrist: Vec2(0.4, 0.7)), frames: 20)
        XCTAssertNotNil(lastMove(e), "…and the cursor is no longer held")
    }

    func testDisablingLookUpMidLatchUnblocksClicks() {
        feed(SyntheticHand.openRelaxed(), frames: 10)
        feed(SyntheticHand.pinchFinger(.ring, gap: 0.04), frames: 16)
        engine.config.lookUpEnabled = false
        feed(SyntheticHand.openRelaxed(), frames: 12)
        let e = feed(SyntheticHand.mouseTap(indexDown: true), frames: 8)
            + feed(SyntheticHand.openRelaxed(), frames: 8)
        XCTAssertEqual(downs(e), [.left])
    }

    func testZoomStillWorksWhenThePrimaryPinchesFirst() {
        arm()
        // The primary pinches alone long enough to begin (not announce) a press…
        feed(SyntheticHand.pinching([.index], gap: 0.04, wrist: Vec2(0.65, 0.7)), frames: 10)
        // …then the second hand joins and both spread.
        var e: [GestureEvent] = []
        for i in 0..<20 {
            t += 1.0 / 30
            let spread = 0.15 + Double(i) * 0.015
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.pinching([.index], gap: 0.04, wrist: Vec2(0.5 + spread, 0.7), chirality: .right),
                SyntheticHand.pinching([.index], gap: 0.04, wrist: Vec2(0.5 - spread, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertTrue(e.contains(.zoom(.zoomIn)))
        XCTAssertEqual(downs(e), [], "a pinch that becomes half of a zoom never clicks or drags")
    }

    /// Pointing with the thumb resting along the index finger: inside the
    /// approach zone (ratio ≈ 0.58) but never pinching.
    private func pointingThumbBesideIndex(wrist: Vec2) -> Hand {
        var hand = SyntheticHand.pointing(wrist: wrist)
        let thumbTip = hand[.indexTip]! + Vec2(-0.05, 0.57) * 0.15
        hand.setPoint(thumbTip, for: .thumbTip)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.72), for: .thumbIP)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.45), for: .thumbMP)
        return hand
    }


    // MARK: - Real-webcam geometry (from the recorded session)




    func testThumbTouchingTheDeeplyFoldedMiddleFingerIsNotARightClick() {
        // Measured: while pointing, the thumb tip often sits right on the
        // folded middle fingertip (thumb→middle 0.08–0.11, middle reach ≈0.2).
        feed(SyntheticHand.pointingAsSeenByWebcam(thumbGap: 0.08), frames: 8)
        let e = feed(SyntheticHand.pointingAsSeenByWebcam(thumbGap: 0.08), frames: 30)
            + feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 12)
        XCTAssertEqual(downs(e), [], "a thumb resting on a folded finger is not a pinch")
    }


    // MARK: - Open hand moves the cursor (as upstream Pawvis); flicks still swipe

    func testOpenHandMovesTheCursor() {
        arm()
        feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.45, 0.7)), frames: 12)
        var e: [GestureEvent] = []
        for i in 0..<20 {
            e += feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.45 + Double(i) * 0.005, 0.7)))
        }
        XCTAssertGreaterThan(e.filter { if case .move = $0 { return true } else { return false } }.count, 5,
                             "an open hand drives the cursor")
        XCTAssertEqual(swipes(e), [], "an ordinary move is not a flick")
    }

    func testFlickSwipesAndSnapsTheCursorBack() {
        arm()
        let settle = feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.5, 0.7)), frames: 15)
        let before = lastMove(settle)!
        var e: [GestureEvent] = []
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.5, 0.7 - Double(i) * 0.03)))
        }
        XCTAssertEqual(swipes(e), ["4up"])
        // The flick dragged the cursor; once it fires, the cursor returns.
        guard let swipeAt = e.firstIndex(where: { if case .swipe = $0 { return true } else { return false } }) else {
            return XCTFail("no swipe")
        }
        let snap = e[swipeAt...].lazy.compactMap { ev -> Vec2? in
            if case .move(let p) = ev { return p } else { return nil } }.first
        XCTAssertNotNil(snap)
        XCTAssertLessThan(snap!.distance(to: before), 0.03, "the cursor snaps back to where the flick began")
    }



    func testRingAndPinkyStillNeedATruePinch() {
        arm()
        let e = feed(SyntheticHand.pinching([.ring], gap: 0.25), frames: 16)
            + feed(SyntheticHand.pinching([.little], gap: 0.25), frames: 16)
        XCTAssertEqual(e.filter { $0 == .lookUp }.count, 0)
        XCTAssertEqual(switcher(e), [])
    }


    func testFistDoesNotTakeControlAnOpenHandDoes() {
        XCTAssertNil(lastMove(feed(SyntheticHand.fist(), frames: 10)))
        XCTAssertNotNil(lastMove(feed(SyntheticHand.openRelaxed(), frames: 15)))
    }
}
