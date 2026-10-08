import XCTest
@testable import PawvisCore

final class PinchPoseTests: XCTestCase {
    private func features(_ hand: Hand) -> HandFeatures {
        HandFeatures(hand: hand)!
    }

    func testPointingIsPointerPoseWithNoPinch() {
        let f = features(SyntheticHand.pointing())
        XCTAssertTrue(f.isPointerPose())
        XCTAssertNil(f.swipeFingerCount())
        XCTAssertEqual(f.fingersPinched(below: 0.7), [])
    }

    func testSingleFingerPinches() {
        for finger in Finger.allCases {
            let f = features(SyntheticHand.pinching([finger], gap: 0.1))
            XCTAssertEqual(f.fingersPinched(below: 0.35), [finger], "\(finger)")
        }
    }

    func testThreeTipPinch() {
        let f = features(SyntheticHand.pinching([.index, .middle], gap: 0.1))
        XCTAssertEqual(f.fingersPinched(below: 0.35), [.index, .middle])
    }

    func testOpenPinchIsNotPinched() {
        let f = features(SyntheticHand.pinching([.index], gap: 1.0))
        XCTAssertEqual(f.fingersPinched(below: 0.5), [])
    }

    func testPinchIsScaleInvariant() {
        let near = features(SyntheticHand.pinching([.index], gap: 0.1, scale: 0.25))
        let far = features(SyntheticHand.pinching([.index], gap: 0.1, scale: 0.06))
        XCTAssertEqual(near.fingersPinched(below: 0.35), [.index])
        XCTAssertEqual(far.fingersPinched(below: 0.35), [.index])
    }

    func testThumbRestingOnTheFoldedMiddleIsNotAPinch() {
        // Measured: resting thumb ≈0.25 from the folded middle tip, or right on
        // it (≈0.08) with the middle folded deep (reach ≈0.2).
        for gap in [0.25, 0.08] {
            let f = features(SyntheticHand.pointingAsSeenByWebcam(thumbGap: gap))
            XCTAssertEqual(f.isFolded(.middle), true)
            XCTAssertEqual(f.fingersPinched(below: GestureConfig.default.engageRatio), [], "gap \(gap)")
            XCTAssertEqual(f.fingersApproaching(below: 0.63), [], "gap \(gap)")
        }
    }

    func testReachSeparatesRaisedFromFolded() {
        let f = features(SyntheticHand.pointingAsSeenByWebcam())
        XCTAssertEqual(f.isRaised(.index), true)
        for finger in [Finger.middle, .ring, .little] {
            XCTAssertEqual(f.isRaised(finger), false, "\(finger)")
            XCTAssertEqual(f.isFolded(finger), true, "\(finger)")
        }
    }

    func testSwipePoses() {
        XCTAssertEqual(features(SyntheticHand.swipePose(.three)).swipeFingerCount(), .three)
        XCTAssertEqual(features(SyntheticHand.swipePose(.four)).swipeFingerCount(), .four)
    }

    func testFistIsNeitherPointerNorSwipe() {
        let f = features(SyntheticHand.fist())
        XCTAssertFalse(f.isPointerPose())
        XCTAssertNil(f.swipeFingerCount())
    }
}
