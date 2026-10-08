import XCTest
@testable import PawvisCore

final class AppSwitcherTrackerTests: XCTestCase {
    func testBeginStepsAndCommit() {
        var s = AppSwitcherTracker()
        XCTAssertEqual(s.begin(at: 0.5), .begin)
        XCTAssertEqual(s.move(to: 0.54, step: 0.05), [])
        XCTAssertEqual(s.move(to: 0.61, step: 0.05), [.next, .next])
        XCTAssertEqual(s.move(to: 0.54, step: 0.05), [.previous])
        XCTAssertEqual(s.end(commit: true), .commit)
        XCTAssertFalse(s.active)
    }

    func testCancelAndInactiveEnd() {
        var s = AppSwitcherTracker()
        XCTAssertNil(s.end(commit: true))
        _ = s.begin(at: 0.5)
        XCTAssertEqual(s.end(commit: false), .cancel)
        XCTAssertEqual(s.move(to: 0.9, step: 0.05), [])
    }
}
