import Foundation

/// Keeps the cursor still while fingers close into a pinch, then hands it
/// back to the fingertip without a jump.
///
/// The cursor rides the index fingertip, and a pinch moves that tip toward
/// the thumb — so without this the cursor slides off its target as you
/// click, and leaps when the pinch opens. While frozen, `point` returns the
/// pin. On unfreeze, the gap between the pin and the fingertip becomes an
/// offset that fades to zero over `decaySeconds`, so the cursor resumes from
/// exactly where it was and drifts back onto the fingertip.
public struct PointerAnchor: Equatable, Sendable {
    public var decaySeconds: TimeInterval
    public private(set) var frozenAt: Vec2?
    private var offset: Vec2 = .zero
    private var offsetSince: TimeInterval = 0
    /// While true the offset is frozen at its banked value (a press is held).
    private var holding = false

    public init(decaySeconds: TimeInterval = 0.35) {
        self.decaySeconds = decaySeconds
    }

    public var isFrozen: Bool { frozenAt != nil }

    /// Pin the cursor at `point`. Further calls while frozen keep the first pin.
    public mutating func freeze(at point: Vec2) {
        if frozenAt == nil { frozenAt = point }
    }

    /// Release the pin; the cursor continues from it relative to `raw`.
    public mutating func unfreeze(raw: Vec2, at time: TimeInterval) {
        guard let pin = frozenAt else { return }
        frozenAt = nil
        offset = pin - raw
        offsetSince = time
        holding = false
    }

    /// Stop the offset fading (a press is being dragged: drifting the cursor
    /// under a held button would move what is being dragged). Keeps whatever
    /// part of the offset is left. Idempotent: call it every frame of a press.
    public mutating func holdOffset(at time: TimeInterval) {
        guard !holding else { return }
        offset = offset * remainingFraction(at: time)
        offsetSince = time
        holding = true
    }

    /// Let the held offset fade again, starting at `time`.
    public mutating func releaseHold(at time: TimeInterval) {
        guard holding else { return }
        holding = false
        offsetSince = time
    }

    public func point(raw: Vec2, at time: TimeInterval) -> Vec2 {
        if let pin = frozenAt { return pin }
        return raw + offset * remainingFraction(at: time)
    }

    public mutating func reset() {
        frozenAt = nil
        offset = .zero
        offsetSince = 0
        holding = false
    }

    private func remainingFraction(at time: TimeInterval) -> Double {
        if holding { return 1 }
        guard decaySeconds > 0 else { return 0 }
        return min(max(1 - (time - offsetSince) / decaySeconds, 0), 1)
    }
}
