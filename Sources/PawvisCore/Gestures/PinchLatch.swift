import Foundation

/// The mouse buttons' hysteresis + debounce machine for pinches that aren't
/// mouse buttons (Look Up, the app switcher).
public struct PinchLatch: Equatable, Sendable {
    public enum Transition: Equatable, Sendable { case engaged, released }

    public private(set) var engaged = false
    private var frames = 0

    public init() {}

    /// `ratio` nil (joints missing) holds the state. `blocked` only stops
    /// engaging — a held latch always releases.
    public mutating func update(ratio: Double?, engage: Double, release: Double,
                                debounce: Int, blocked: Bool) -> Transition? {
        guard let ratio else {
            frames = 0
            return nil
        }
        if !engaged {
            guard !blocked, ratio < engage else {
                frames = 0
                return nil
            }
            frames += 1
            guard frames >= debounce else { return nil }
            frames = 0
            engaged = true
            return .engaged
        }
        guard ratio > release else {
            frames = 0
            return nil
        }
        frames += 1
        guard frames >= debounce else { return nil }
        frames = 0
        engaged = false
        return .released
    }

    public mutating func reset() {
        engaged = false
        frames = 0
    }
}
