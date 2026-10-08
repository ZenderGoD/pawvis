import XCTest
@testable import PawvisCore

/// Saved settings hold every engine tuning value, so a retuned default never
/// reaches an existing install unless the tuning is refreshed explicitly.
final class TuningRefreshTests: XCTestCase {
    func testRefreshAdoptsCurrentTuningAndKeepsUserChoices() {
        var saved = GestureConfig.default
        // Stale tuning from an earlier build…
        saved.pinchEngageRatio = 0.35
        saved.pinchReleaseHysteresis = 0.12
        saved.pinchApproachMargin = 0.45
        saved.pressAnnounceDelay = 0.3
        saved.swipeMinDistance = 0.10
        saved.swipeWindow = 0.30
        // …and the user's own choices.
        saved.scrollEnabled = false
        saved.swipeEnabled = false
        saved.pointerMode = .relative
        saved.scrollGain = 3.5

        saved.adoptCurrentTuning()

        let fresh = GestureConfig.default
        XCTAssertEqual(saved.pinchEngageRatio, fresh.pinchEngageRatio)
        XCTAssertEqual(saved.pinchReleaseHysteresis, fresh.pinchReleaseHysteresis)
        XCTAssertEqual(saved.pinchApproachMargin, fresh.pinchApproachMargin)
        XCTAssertEqual(saved.pressAnnounceDelay, fresh.pressAnnounceDelay)
        XCTAssertEqual(saved.swipeMinDistance, fresh.swipeMinDistance)
        XCTAssertEqual(saved.swipeWindow, fresh.swipeWindow)
        XCTAssertFalse(saved.scrollEnabled, "switches stay as the user set them")
        XCTAssertFalse(saved.swipeEnabled)
        XCTAssertEqual(saved.pointerMode, .relative)
        XCTAssertEqual(saved.scrollGain, 3.5, "speed preferences stay")
    }

    func testTuningVersionIsPositive() {
        XCTAssertGreaterThan(GestureConfig.tuningVersion, 0)
    }

    func testClickPinchIsLight() {
        XCTAssertEqual(GestureConfig.default.pinchEngageRatio, 0.20, accuracy: 1e-9)
    }
}
