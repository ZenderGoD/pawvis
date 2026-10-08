import XCTest
@testable import PawvisCore

final class PinchLatchTests: XCTestCase {
    private func step(_ l: inout PinchLatch, _ r: Double?, blocked: Bool = false) -> PinchLatch.Transition? {
        l.update(ratio: r, engage: 0.35, release: 0.47, debounce: 2, blocked: blocked)
    }

    func testEngagesAfterDebounceAndReleasesWithHysteresis() {
        var l = PinchLatch()
        XCTAssertNil(step(&l, 0.1))
        XCTAssertEqual(step(&l, 0.1), .engaged)
        XCTAssertNil(step(&l, 0.40))      // inside the band: holds
        XCTAssertNil(step(&l, 0.40))
        XCTAssertNil(step(&l, 0.9))
        XCTAssertEqual(step(&l, 0.9), .released)
    }

    func testBlockedPreventsEngageOnly() {
        var l = PinchLatch()
        XCTAssertNil(step(&l, 0.1, blocked: true))
        XCTAssertNil(step(&l, 0.1, blocked: true))
        XCTAssertFalse(l.engaged)
        _ = step(&l, 0.1); _ = step(&l, 0.1)
        XCTAssertTrue(l.engaged)
        _ = step(&l, 0.9, blocked: true)
        XCTAssertEqual(step(&l, 0.9, blocked: true), .released)
    }

    func testMissingRatioHolds() {
        var l = PinchLatch()
        _ = step(&l, 0.1); _ = step(&l, 0.1)
        XCTAssertNil(step(&l, nil))
        XCTAssertTrue(l.engaged)
    }
}
