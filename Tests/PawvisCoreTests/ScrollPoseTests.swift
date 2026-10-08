import XCTest
@testable import PawvisCore

/// Upstream Pawvis's scroll, restored: index and pinky up, middle and ring
/// folded down, then move the hand.
final class ScrollPoseTests: XCTestCase {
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

    private func scrolls(_ e: [GestureEvent]) -> [(Double, Double)] {
        e.compactMap { if case .scroll(let x, let y) = $0 { return (x, y) } else { return nil } }
    }

    /// The scroll pose as a webcam above the screen sees it: middle and ring
    /// curled toward the camera (chains read straight, tips short of the
    /// knuckles' reach).
    private func scrollPoseCurledTowardCamera(wrist: Vec2) -> Hand {
        var hand = SyntheticHand.openRelaxed(wrist: wrist)
        for finger in [Finger.middle, .ring] {
            let mcp = hand[finger.mcp]!
            hand.setPoint(mcp.lerp(to: wrist, t: 0.3), for: finger.pip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.55), for: finger.dip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.8), for: finger.tip)
        }
        return hand
    }

    func testScrollPoseScrollsUpAndDown() {
        feed(SyntheticHand.openRelaxed(), frames: 10)
        var e = feed(SyntheticHand.scrollPose(), frames: 6)
        for i in 1...10 { e += feed(SyntheticHand.scrollPose(wrist: Vec2(0.5, 0.7 - Double(i) * 0.02))) }
        XCTAssertFalse(scrolls(e).isEmpty)
        XCTAssertTrue(e.allSatisfy { if case .buttonDown = $0 { return false } else { return true } })
    }

    func testScrollPoseWorksWithFingersCurledTowardTheCamera() {
        feed(SyntheticHand.openRelaxed(), frames: 10)
        var e = feed(scrollPoseCurledTowardCamera(wrist: Vec2(0.5, 0.7)), frames: 6)
        for i in 1...10 { e += feed(scrollPoseCurledTowardCamera(wrist: Vec2(0.5, 0.7 - Double(i) * 0.02))) }
        XCTAssertFalse(scrolls(e).isEmpty)
    }

    func testOpeningTheHandEndsTheScroll() {
        feed(SyntheticHand.openRelaxed(), frames: 10)
        feed(SyntheticHand.scrollPose(), frames: 6)
        feed(SyntheticHand.openRelaxed(), frames: 4) // the release debounce
        let e = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.6)), frames: 10)
        XCTAssertTrue(scrolls(e).isEmpty)
    }

    func testAThreeTipPinchNoLongerScrolls() {
        feed(SyntheticHand.openRelaxed(), frames: 10)
        var e = feed(SyntheticHand.pinching([.index, .middle], gap: 0.04), frames: 12)
        for i in 1...8 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.04, wrist: Vec2(0.5, 0.7 - Double(i) * 0.02)))
        }
        XCTAssertTrue(scrolls(e).isEmpty)
    }
}
