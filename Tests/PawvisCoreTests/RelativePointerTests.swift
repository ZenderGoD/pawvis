import XCTest
@testable import PawvisCore

/// Trackpad-style pointing: control starts where the cursor already is, and
/// the hand moves it from there.
final class RelativePointerTests: XCTestCase {
    private var engine: GestureEngine!
    private var t: TimeInterval = 0

    override func setUp() {
        var config = GestureConfig.default
        config.interactionBox = InteractionBox(xMin: 0, xMax: 1, yMin: 0, yMax: 1)
        config.reachMode = .manual
        config.mirrorCamera = false
        config.smoothing = OneEuroFilter.Params(minCutoff: 1e9, beta: 0, dCutoff: 1e9)
        config.pointerMode = .relative // opt-in; the default is Pawvis's mapping
        engine = GestureEngine(config: config)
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

    private func lastMove(_ e: [GestureEvent]) -> Vec2? {
        e.reversed().lazy.compactMap { if case .move(let p) = $0 { return p } else { return nil } }.first
    }

    func testDefaultIsPawvisMappingOnThePalm() {
        // As upstream Pawvis: the palm drives the cursor, and hand position
        // maps to screen position. Trackpad-style is the opt-in.
        XCTAssertEqual(GestureConfig.default.pointerMode, .absolute)
        XCTAssertEqual(GestureConfig.default.pointerSource, .palmCenter)
    }

    func testControlStartsWhereTheCursorAlreadyIs() {
        engine.systemCursor = Vec2(0.3, 0.6)
        let e = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)), frames: 10)
        let first = e.lazy.compactMap { if case .move(let p) = $0 { return p } else { return nil } }.first
        XCTAssertNotNil(first)
        XCTAssertEqual(first!.x, 0.3, accuracy: 0.01, "no jump to the hand's mapped spot")
        XCTAssertEqual(first!.y, 0.6, accuracy: 0.01)
    }

    func testHandMovementMovesTheCursorFromThere() {
        engine.systemCursor = Vec2(0.3, 0.6)
        feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)), frames: 10)
        engine.systemCursor = nil
        let e = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.6, 0.7)), frames: 10)
        let p = lastMove(e)!
        XCTAssertEqual(p.x, 0.4, accuracy: 0.02, "moved right by the hand's travel")
        XCTAssertEqual(p.y, 0.6, accuracy: 0.02)
    }

    func testEdgeStopsTheCursorWithoutStickingIt() {
        engine.systemCursor = Vec2(0.95, 0.5)
        feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)), frames: 10)
        engine.systemCursor = nil
        feed(SyntheticHand.openRelaxed(wrist: Vec2(0.7, 0.7)), frames: 10) // pushes past the edge
        let back = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.65, 0.7)), frames: 10)
        let p = lastMove(back)!
        XCTAssertEqual(p.x, 0.95, accuracy: 0.02, "moving back leaves the edge at once")
    }

    func testMovingTheRealMouseIsPickedUp() {
        engine.systemCursor = Vec2(0.3, 0.6)
        feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)), frames: 10)
        engine.systemCursor = Vec2(0.8, 0.2) // the user moved the trackpad
        feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)))
        engine.systemCursor = nil // (in the app it then tracks the moves we post)
        let e = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.55, 0.7)), frames: 10)
        let p = lastMove(e)!
        XCTAssertEqual(p.x, 0.85, accuracy: 0.02, "continues from the real cursor")
        XCTAssertEqual(p.y, 0.2, accuracy: 0.02)
    }

    func testAbsoluteModeStillMapsTheHand() {
        engine.config.pointerMode = .absolute
        engine.systemCursor = Vec2(0.3, 0.6)
        let e = feed(SyntheticHand.openRelaxed(wrist: Vec2(0.5, 0.7)), frames: 10)
        let p = lastMove(e)!
        XCTAssertGreaterThan(p.distance(to: Vec2(0.3, 0.6)), 0.1)
    }
}
