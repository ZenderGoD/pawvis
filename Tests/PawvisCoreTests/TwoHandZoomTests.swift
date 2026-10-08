import XCTest
@testable import PawvisCore

final class TwoHandZoomTests: XCTestCase {
    func testSpreadZoomsInCloseZoomsOut() {
        var z = TwoHandZoom()
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.4, 0.5), Vec2(0.6, 0.5)), step: 0.06), [])
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.33, 0.5), Vec2(0.67, 0.5)), step: 0.06), [.zoomIn, .zoomIn])
        // 0.32 anchor → 0.24 apart: one step back (clear of the exact boundary).
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.38, 0.5), Vec2(0.62, 0.5)), step: 0.06), [.zoomOut])
    }

    func testEndingResetsAnchor() {
        var z = TwoHandZoom()
        _ = z.update(pinchPoints: (Vec2(0.4, 0.5), Vec2(0.6, 0.5)), step: 0.06)
        XCTAssertEqual(z.update(pinchPoints: nil, step: 0.06), [])
        XCTAssertFalse(z.active)
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.1, 0.5), Vec2(0.9, 0.5)), step: 0.06), [])
    }
}
