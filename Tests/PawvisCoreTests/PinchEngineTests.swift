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

    private func arm() { feed(SyntheticHand.pointing(), frames: 6) }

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
        XCTAssertEqual(c.rightClickFinger, .middle)
        XCTAssertEqual(c.scrollAxes, .both)
        XCTAssertEqual(c.engageRatio, c.pinchEngageRatio)
    }

    func testFistDoesNotArmPointingDoes() {
        XCTAssertNil(lastMove(feed(SyntheticHand.fist(), frames: 10)))
        let e = feed(SyntheticHand.pointing(), frames: 6)
        XCTAssertNotNil(lastMove(e))
    }

    func testIndexPinchClicks() {
        arm()
        // Landmark smoothing makes the tips converge over ~8 frames.
        let down = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 12)
        let up = feed(SyntheticHand.pointing(), frames: 12)
        let all = down + up
        XCTAssertEqual(downs(all), [.left])
        XCTAssertEqual(ups(all), [.left])
    }

    func testMiddlePinchRightClicks() {
        arm()
        let all = feed(SyntheticHand.pinching([.middle], gap: 0.04), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        XCTAssertEqual(downs(all), [.right])
        XCTAssertEqual(ups(all), [.right])
    }

    func testHeldPinchAnnouncesAfterTapWindow() {
        arm()
        // Held still past pressAnnounceDelay (0.60 s ≈ 18 frames): the down is sent
        // while still held (long-press works), before any release.
        let e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 36)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [])
    }

    func testThreeTipScrollFromPointingDoesNotClick() {
        arm()
        // Index closes first (the realistic order), middle joins 2 frames later.
        var e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 3)
        e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.04), frames: 12)
        // Move the pinched hand up: scrolls.
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.04,
                                             wrist: Vec2(0.5, 0.7 - Double(i) * 0.02)))
        }
        e += feed(SyntheticHand.pointing(wrist: Vec2(0.5, 0.58)), frames: 12)
        XCTAssertEqual(downs(e), [], "forming the scroll pinch must not click")
        XCTAssertTrue(e.contains { if case .scroll = $0 { return true } else { return false } })
    }

    func testScrollIsTwoAxis() {
        arm()
        var e = feed(SyntheticHand.pinching([.index, .middle], gap: 0.04), frames: 12)
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.04,
                                             wrist: Vec2(0.5 + Double(i) * 0.02, 0.7)))
        }
        let dx = e.reduce(0.0) { if case .scroll(let x, _) = $1 { return $0 + x } else { return $0 } }
        XCTAssertNotEqual(dx, 0)
    }

    func testCursorFollowsIndexTip() {
        // Camera space is mirrored onto the screen: wrist right → cursor left.
        arm()
        let a = lastMove(feed(SyntheticHand.pointing(wrist: Vec2(0.4, 0.7)), frames: 15))!
        let b = lastMove(feed(SyntheticHand.pointing(wrist: Vec2(0.6, 0.7)), frames: 15))!
        XCTAssertLessThan(b.x, a.x)
    }

    func testReleasingPinchDoesNotJumpCursor() {
        arm()
        feed(SyntheticHand.pointing(), frames: 20)
        let e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        // The first move after release starts from the press point (no jump);
        // later moves glide back onto the fingertip.
        guard let upIndex = e.firstIndex(where: { if case .buttonUp = $0 { return true } else { return false } }),
              case .buttonUp(_, let upAt, _) = e[upIndex] else {
            return XCTFail("no click")
        }
        let firstMove = e[(upIndex + 1)...].lazy.compactMap { ev -> Vec2? in
            if case .move(let p) = ev { return p } else { return nil }
        }.first
        if let firstMove {
            XCTAssertLessThan(firstMove.distance(to: upAt), 0.03)
        }
    }


    func testZeroAnnounceDelayPostsDownOnThePressFrame() {
        var config = GestureConfig.default
        config.pressAnnounceDelay = 0
        engine = GestureEngine(config: config)
        arm()
        let e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 12)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(GestureConfig.default.pressAnnounceDelay, 0.60, accuracy: 1e-9)
    }

    func testHandArrivingMidPinchStillGetsACursorAndClicks() {
        engine.config.controlTrigger = .anyHand
        let e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        XCTAssertNotNil(e.first { if case .move = $0 { return true } else { return false } })
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [.left])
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

    func testThreeFingerFlickSwipes() {
        arm()
        var e = feed(SyntheticHand.swipePose(.three), frames: 12) // settle
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.three, wrist: Vec2(0.5 - Double(i) * 0.03, 0.7)))
        }
        // Camera x shrinking = the user's hand moving right (mirrored view).
        XCTAssertEqual(swipes(e), ["3right"])
        XCTAssertEqual(downs(e), [])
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
        let e = feed(SyntheticHand.pinching([.ring], gap: 0.04), frames: 16)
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

    func testFiveTipGatherIsAGrabNotAScroll() {
        arm()
        var e: [GestureEvent] = []
        for i in 0..<30 {
            let frame = feed(SyntheticHand.gatheredForward(wrist: Vec2(0.5, 0.7 - Double(i) * 0.01)))
            // Index and middle reach the thumb a few frames before ring and
            // pinky; once all five have gathered, nothing may scroll.
            if i >= 15 { e += frame }
        }
        XCTAssertFalse(e.contains { if case .scroll = $0 { return true } else { return false } },
                       "all five tips bunched is the grab gesture, not the three-tip scroll")
        XCTAssertEqual(downs(e), [], "…and not a click either")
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
        arm()
        feed(SyntheticHand.pinching([.ring], gap: 0.04), frames: 16)
        engine.config.lookUpEnabled = false
        feed(SyntheticHand.pointing(), frames: 12)
        let e = feed(SyntheticHand.pinching([.index], gap: 0.04), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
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

    func testThumbRestingBesideIndexDoesNotFreezeTheCursorForever() {
        feed(pointingThumbBesideIndex(wrist: Vec2(0.5, 0.7)), frames: 20)
        var late: [GestureEvent] = []
        for i in 0..<30 {
            let e = feed(pointingThumbBesideIndex(wrist: Vec2(0.5 + Double(i) * 0.008, 0.7)))
            if i >= 15 { late += e }
        }
        XCTAssertNotNil(lastMove(late), "a pinch that never closes stops holding the cursor")
        XCTAssertEqual(downs(late), [])
    }

    // MARK: - Real-webcam geometry (from the recorded session)

    func testWebcamPointingHandMovesTheCursorAndNeverSwipes() {
        feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 8)
        var e: [GestureEvent] = []
        for i in 0..<20 {
            e += feed(SyntheticHand.pointingAsSeenByWebcam(wrist: Vec2(0.4 + Double(i) * 0.01, 0.7)))
        }
        XCTAssertNotNil(lastMove(e), "the pointing hand drives the cursor")
        XCTAssertEqual(swipes(e), [], "curled-toward-camera fingers are not 'up'")
        XCTAssertEqual(downs(e), [], "a thumb resting on the curled middle finger is not a click")
    }

    func testWebcamPinchesClickAndRightClick() {
        feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 8)
        let left = feed(SyntheticHand.pinchingAsSeenByWebcam([.index], gap: 0.05), frames: 12)
            + feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 12)
        XCTAssertEqual(downs(left), [.left])
        let right = feed(SyntheticHand.pinchingAsSeenByWebcam([.middle], gap: 0.05), frames: 12)
            + feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 12)
        XCTAssertEqual(downs(right), [.right])
    }

    func testWebcamThreeTipScrollWithRingAndPinkyCurledNearTheThumb() {
        feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 8)
        var e = feed(SyntheticHand.pinchingAsSeenByWebcam([.index, .middle], gap: 0.05), frames: 12)
        for i in 1...8 {
            e += feed(SyntheticHand.pinchingAsSeenByWebcam([.index, .middle], gap: 0.05,
                                                           wrist: Vec2(0.5, 0.7 - Double(i) * 0.02)))
        }
        XCTAssertTrue(e.contains { if case .scroll = $0 { return true } else { return false } })
        XCTAssertEqual(downs(e), [])
    }

    func testThumbTouchingTheDeeplyFoldedMiddleFingerIsNotARightClick() {
        // Measured: while pointing, the thumb tip often sits right on the
        // folded middle fingertip (thumb→middle 0.08–0.11, middle reach ≈0.2).
        feed(SyntheticHand.pointingAsSeenByWebcam(thumbGap: 0.08), frames: 8)
        let e = feed(SyntheticHand.pointingAsSeenByWebcam(thumbGap: 0.08), frames: 30)
            + feed(SyntheticHand.pointingAsSeenByWebcam(), frames: 12)
        XCTAssertEqual(downs(e), [], "a thumb resting on a folded finger is not a pinch")
    }

    func testMiddleFirstThenIndexWhileMovingScrollsInsteadOfRightDragging() {
        // Measured: middle closes first, the hand starts moving, and the index
        // joins ~0.3–0.5 s later.
        arm()
        var e = feed(SyntheticHand.pinching([.middle], gap: 0.04), frames: 10)
        // Index approaching (thumb→index ≈0.3) while the hand already moves up.
        for i in 1...6 {
            var hand = SyntheticHand.pinching([.middle], gap: 0.04, wrist: Vec2(0.5, 0.7 - Double(i) * 0.015))
            let thumb = hand[.thumbTip]!
            hand.setPoint(thumb + Vec2(0.0, -0.30) * 0.15, for: .indexTip)
            e += feed(hand)
        }
        for i in 7...20 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.04,
                                             wrist: Vec2(0.5, 0.7 - Double(i) * 0.015)))
        }
        XCTAssertTrue(e.contains { if case .scroll = $0 { return true } else { return false } })
        XCTAssertEqual(downs(e), [], "the forming scroll pinch must not right-drag")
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

    func testALightPinchClicks() {
        // Fingertips close, not pressed together (thumb→index ≈0.17).
        arm()
        let e = feed(SyntheticHand.pinching([.index], gap: 0.17), frames: 14)
            + feed(SyntheticHand.pointing(), frames: 14)
        XCTAssertEqual(downs(e), [.left])
    }

    func testALightPinchRightClicks() {
        arm()
        let e = feed(SyntheticHand.pinching([.middle], gap: 0.17), frames: 14)
            + feed(SyntheticHand.pointing(), frames: 14)
        XCTAssertEqual(downs(e), [.right])
    }

    func testRingAndPinkyStillNeedATruePinch() {
        arm()
        let e = feed(SyntheticHand.pinching([.ring], gap: 0.25), frames: 16)
            + feed(SyntheticHand.pinching([.little], gap: 0.25), frames: 16)
        XCTAssertEqual(e.filter { $0 == .lookUp }.count, 0)
        XCTAssertEqual(switcher(e), [])
    }

    func testFingersSweepingPastTheThumbWhileOpeningDoNotScroll() {
        // Raising an open hand: index and middle tips pass the thumb while
        // ring and pinky are already up — not the three-tip scroll pinch.
        arm()
        var e: [GestureEvent] = []
        for i in 0..<14 {
            var hand = SyntheticHand.swipePose(.four, wrist: Vec2(0.5, 0.7 - Double(i) * 0.01))
            let thumb = hand[.thumbTip]!
            hand.setPoint(thumb + Vec2(0.03, 0) * 0.15, for: .indexTip)
            hand.setPoint(thumb + Vec2(0.05, 0) * 0.15, for: .middleTip)
            e += feed(hand)
        }
        XCTAssertFalse(e.contains { if case .scroll = $0 { return true } else { return false } })
    }
}
