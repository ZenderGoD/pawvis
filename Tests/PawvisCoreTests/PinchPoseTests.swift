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

    func testThumbRestingOnCurledMiddleIsNotAPinch() {
        let f = features(SyntheticHand.pointingThumbOnMiddle())
        XCTAssertEqual(f.isCurled(.middle), true)
        XCTAssertLessThan(f.pinchRatio(to: .middle)!, 0.35) // close…
        XCTAssertEqual(f.fingersPinched(below: 0.7), [])    // …but curled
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
