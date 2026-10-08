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
        XCTAssertEqual(c.pointerSource, .indexTip)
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
        let down = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 12)
        let up = feed(SyntheticHand.pointing(), frames: 12)
        let all = down + up
        XCTAssertEqual(downs(all), [.left])
        XCTAssertEqual(ups(all), [.left])
    }

    func testMiddlePinchRightClicks() {
        arm()
        let all = feed(SyntheticHand.pinching([.middle], gap: 0.1), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        XCTAssertEqual(downs(all), [.right])
        XCTAssertEqual(ups(all), [.right])
    }

    func testHeldPinchAnnouncesAfterTapWindow() {
        arm()
        // Held still past dragStartDelay (0.30 s ≈ 9 frames): the down is sent
        // while still held (long-press works), before any release.
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 24)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [])
    }

    func testThreeTipScrollFromPointingDoesNotClick() {
        arm()
        // Index closes first (the realistic order), middle joins 2 frames later.
        var e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 3)
        e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1), frames: 12)
        // Move the pinched hand up: scrolls.
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1,
                                             wrist: Vec2(0.5, 0.7 - Double(i) * 0.02)))
        }
        e += feed(SyntheticHand.pointing(wrist: Vec2(0.5, 0.58)), frames: 12)
        XCTAssertEqual(downs(e), [], "forming the scroll pinch must not click")
        XCTAssertTrue(e.contains { if case .scroll = $0 { return true } else { return false } })
    }

    func testScrollIsTwoAxis() {
        arm()
        var e = feed(SyntheticHand.pinching([.index, .middle], gap: 0.1), frames: 12)
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1,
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
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        // Any move in the first frames after release stays within a small
        // step of the press point.
        guard case .buttonUp(_, let upAt, _)? = e.first(where: {
            if case .buttonUp = $0 { return true } else { return false } }) else {
            return XCTFail("no click")
        }
        if let move = lastMove(e) {
            XCTAssertLessThan(move.distance(to: upAt), 0.02)
        }
    }

    func testThumbRestingOnCurledMiddleKeepsCursorMoving() {
        feed(SyntheticHand.pointingThumbOnMiddle(), frames: 6)
        let a = lastMove(feed(SyntheticHand.pointingThumbOnMiddle(wrist: Vec2(0.4, 0.7)), frames: 15))
        let b = lastMove(feed(SyntheticHand.pointingThumbOnMiddle(wrist: Vec2(0.6, 0.7)), frames: 15))
        XCTAssertNotNil(a); XCTAssertNotNil(b)
        XCTAssertLessThan(b!.x, a!.x) // mirrored

        XCTAssertEqual(downs(feed(SyntheticHand.pointingThumbOnMiddle(), frames: 10)), [])
    }

    func testZeroAnnounceDelayPostsDownOnThePressFrame() {
        var config = GestureConfig.default
        config.pressAnnounceDelay = 0
        engine = GestureEngine(config: config)
        arm()
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 12)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(GestureConfig.default.pressAnnounceDelay, 0.30, accuracy: 1e-9)
    }

    func testHandArrivingMidPinchStillGetsACursorAndClicks() {
        engine.config.controlTrigger = .anyHand
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        XCTAssertNotNil(e.first { if case .move = $0 { return true } else { return false } })
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [.left])
    }

    func testForceReleaseWithUnannouncedPressSendsNothing() {
        arm()
        // Press begun (~frame 9) but not yet announced (needs 0.3 s more).
        feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 11)
        XCTAssertEqual(engine.forceRelease(at: t), [])
    }

    private func swipes(_ e: [GestureEvent]) -> [String] {
        e.compactMap { if case .swipe(let n, let d) = $0 { return "\(n.rawValue)\(d.rawValue)" } else { return nil } }
    }

    func testThreeFingerFlickSwipesAndFreezesCursor() {
        arm()
        var e = feed(SyntheticHand.swipePose(.three), frames: 3)
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.three, wrist: Vec2(0.5 - Double(i) * 0.03, 0.7)))
        }
        // Camera x shrinking = the user's hand moving right (mirrored view).
        XCTAssertEqual(swipes(e), ["3right"])
        XCTAssertEqual(downs(e), [])
    }

    func testFourFingerFlickUp() {
        arm()
        var e = feed(SyntheticHand.swipePose(.four), frames: 3)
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
        let e = feed(SyntheticHand.pinching([.ring], gap: 0.1), frames: 16)
        XCTAssertEqual(e.filter { $0 == .lookUp }.count, 1)
        XCTAssertEqual(downs(e), [])
    }

    func testPinkyPinchSwitchesApps() {
        arm()
        var e = feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 12)
        for i in 1...8 {
            // Camera x shrinking = the hand moving right on screen (mirrored).
            e += feed(SyntheticHand.pinching([.little], gap: 0.1,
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
        feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 12)
        XCTAssertEqual(switcher(engine.forceRelease(at: t)), [.cancel])
    }

    func testHandLossCancelsAppSwitcher() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 12)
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
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 + spread, 0.7), chirality: .right),
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 - spread, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertTrue(e.contains(.zoom(.zoomIn)))
        XCTAssertEqual(downs(e), [])
    }

    func testFiveTipGatherIsAGrabNotAScroll() {
        arm()
        var e: [GestureEvent] = []
        for i in 0..<20 {
            e += feed(SyntheticHand.gatheredForward(wrist: Vec2(0.5, 0.7 - Double(i) * 0.01)))
        }
        XCTAssertFalse(e.contains { if case .scroll = $0 { return true } else { return false } },
                       "all five tips bunched is the grab gesture, not the three-tip scroll")
        XCTAssertEqual(downs(e), [], "…and not a click either")
    }

    func testDisablingTheSwitcherMidHoldReleasesCommand() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 12)
        engine.config.appSwitcherEnabled = false
        var e = feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 1)
        XCTAssertEqual(switcher(e), [.cancel], "⌘ must come up when the switcher is turned off")
        e = feed(SyntheticHand.pointing(wrist: Vec2(0.4, 0.7)), frames: 20)
        XCTAssertNotNil(lastMove(e), "…and the cursor is no longer held")
    }

    func testDisablingLookUpMidLatchUnblocksClicks() {
        arm()
        feed(SyntheticHand.pinching([.ring], gap: 0.1), frames: 16)
        engine.config.lookUpEnabled = false
        feed(SyntheticHand.pointing(), frames: 12)
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 12)
            + feed(SyntheticHand.pointing(), frames: 12)
        XCTAssertEqual(downs(e), [.left])
    }

    func testZoomStillWorksWhenThePrimaryPinchesFirst() {
        arm()
        // The primary pinches alone long enough to begin (not announce) a press…
        feed(SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.65, 0.7)), frames: 10)
        // …then the second hand joins and both spread.
        var e: [GestureEvent] = []
        for i in 0..<20 {
            t += 1.0 / 30
            let spread = 0.15 + Double(i) * 0.015
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 + spread, 0.7), chirality: .right),
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 - spread, 0.7), chirality: .left),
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
}
