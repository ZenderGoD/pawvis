import XCTest
@testable import PawvisCore

final class PointerAnchorTests: XCTestCase {
    func testUnfrozenFollowsRaw() {
        let a = PointerAnchor()
        XCTAssertEqual(a.point(raw: Vec2(0.3, 0.4), at: 1), Vec2(0.3, 0.4))
    }

    func testFrozenHoldsFirstPin() {
        var a = PointerAnchor()
        a.freeze(at: Vec2(0.5, 0.5))
        a.freeze(at: Vec2(0.9, 0.9))
        XCTAssertTrue(a.isFrozen)
        XCTAssertEqual(a.point(raw: Vec2(0.1, 0.1), at: 1), Vec2(0.5, 0.5))
    }

    func testUnfreezeStartsAtPinThenFadesToRaw() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 10)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10).x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10.2).x, 0.55, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10.4).x, 0.6, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 11).x, 0.6, accuracy: 1e-9)
    }

    func testRawMovementAfterUnfreezeIsRelative() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 0)
        // Hand moves +0.1 instantly: cursor moves +0.1 from the pin.
        XCTAssertEqual(a.point(raw: Vec2(0.7, 0.5), at: 0).x, 0.6, accuracy: 1e-9)
    }

    func testHoldOffsetPausesDecay() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 0)
        a.holdOffset(at: 0.2)   // offset is now half: -0.05
        a.holdOffset(at: 5.0)   // held: still -0.05, clock restarts here
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 5.0).x, 0.55, accuracy: 1e-9)
    }

    func testReleaseHoldResumesDecayFromThere() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 0)
        a.holdOffset(at: 0.2)      // -0.05 banked
        a.releaseHold(at: 3.0)     // fades from -0.05 starting now
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 3.2).x, 0.575, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 3.4).x, 0.6, accuracy: 1e-9)
    }

    func testResetClearsEverything() {
        var a = PointerAnchor()
        a.freeze(at: Vec2(0.5, 0.5))
        a.reset()
        XCTAssertFalse(a.isFrozen)
        XCTAssertEqual(a.point(raw: Vec2(0.2, 0.2), at: 0), Vec2(0.2, 0.2))
    }
}
