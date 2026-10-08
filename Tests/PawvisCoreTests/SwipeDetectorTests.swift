import XCTest
@testable import PawvisCore

final class SwipeDetectorTests: XCTestCase {
    private let params = SwipeDetector.Params(minDistance: 0.10, window: 0.30, cooldown: 0.6)

    /// Feeds `frames` frames at 30 fps moving the palm by `step` per frame.
    private func run(_ d: inout SwipeDetector, pose: SwipeFingerCount?, from start: Vec2,
                     step: Vec2, frames: Int, t: inout TimeInterval)
        -> [(SwipeFingerCount, SwipeDirection)] {
        var out: [(SwipeFingerCount, SwipeDirection)] = []
        var p = start
        for _ in 0..<frames {
            t += 1.0 / 30
            if let fired = d.update(pose: pose, palm: p, at: t) { out.append(fired) }
            p = p + step
        }
        return out
    }

    func testFlickLeftFiresOnce() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        let fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(-0.03, 0), frames: 8, t: &t)
        XCTAssertEqual(fired.count, 1)
        XCTAssertEqual(fired.first?.0, .three)
        XCTAssertEqual(fired.first?.1, .left)
    }

    func testUpIsNegativeY() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        let fired = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: Vec2(0, -0.03), frames: 8, t: &t)
        XCTAssertEqual(fired.first?.1, .up)
        XCTAssertEqual(fired.first?.0, .four)
    }

    func testSlowDriftNeverFires() {
        var d = SwipeDetector(params: params); var t = 0.0
        let fired = run(&d, pose: .three, from: Vec2(0.2, 0.5), step: Vec2(0.003, 0), frames: 120, t: &t)
        XCTAssertTrue(fired.isEmpty)
    }

    func testDiagonalNeverFires() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        let fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(0.03, 0.03), frames: 8, t: &t)
        XCTAssertTrue(fired.isEmpty)
    }

    func testCooldownThenFiresAgain() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        var fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(-0.03, 0), frames: 16, t: &t)
        XCTAssertEqual(fired.count, 1, "one swipe per flick inside the cooldown")
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 15, t: &t)
        fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(0.03, 0), frames: 8, t: &t)
        XCTAssertEqual(fired.first?.1, .right)
    }

    func testNoPoseNoSwipeAndNotEngaged() {
        var d = SwipeDetector(params: params); var t = 0.0
        let fired = run(&d, pose: nil, from: Vec2(0.5, 0.5), step: Vec2(-0.05, 0), frames: 8, t: &t)
        XCTAssertTrue(fired.isEmpty)
        XCTAssertFalse(d.isEngaged)
    }

    func testPoseNeedsTwoFramesToEngage() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 1, t: &t)
        XCTAssertFalse(d.isEngaged)
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 1, t: &t)
        XCTAssertTrue(d.isEngaged)
    }

    func testRaisingTheHandIntoThePoseNeverSwipes() {
        // Measured: raising four fingers moves the hand upward — that motion
        // must not count as a flick.
        var d = SwipeDetector(params: params); var t = 0.0
        let fired = run(&d, pose: .four, from: Vec2(0.5, 0.8), step: Vec2(0, -0.03), frames: 10, t: &t)
        XCTAssertTrue(fired.isEmpty)
    }

    func testFlickCountsOnlyAfterTheHandSettles() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.8), step: Vec2(0, -0.03), frames: 6, t: &t)
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.62), step: .zero, frames: 10, t: &t) // settle
        let fired = run(&d, pose: .four, from: Vec2(0.5, 0.62), step: Vec2(0, -0.03), frames: 8, t: &t)
        XCTAssertEqual(fired.first?.1, .up)
    }

    func testFlickSurvivesThePoseBlurringOutMidMotion() {
        // Measured: during a fast flick the finger shape drops out for several
        // frames while the palm is still tracked.
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        var fired = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: Vec2(0, 0.03), frames: 1, t: &t)
        fired += run(&d, pose: nil, from: Vec2(0.5, 0.53), step: Vec2(0, 0.03), frames: 5, t: &t)
        XCTAssertEqual(fired.first?.1, .down)
    }

    func testLeavingThePoseForGoodEndsIt() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: .zero, frames: 10, t: &t)
        _ = run(&d, pose: nil, from: Vec2(0.5, 0.5), step: .zero, frames: 15, t: &t)
        XCTAssertFalse(d.isEngaged)
    }
}
