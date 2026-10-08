import Foundation

/// ⌘Tab bookkeeping: while the switcher is open, every `step` of horizontal
/// hand travel moves the selection one app (right = next).
public struct AppSwitcherTracker: Equatable, Sendable {
    public private(set) var active = false
    private var anchorX: Double = 0

    public init() {}

    public mutating func begin(at x: Double) -> AppSwitcherStep {
        active = true
        anchorX = x
        return .begin
    }

    public mutating func move(to x: Double, step: Double) -> [AppSwitcherStep] {
        guard active, step > 0 else { return [] }
        var steps: [AppSwitcherStep] = []
        while x - anchorX >= step {
            anchorX += step
            steps.append(.next)
        }
        while anchorX - x >= step {
            anchorX -= step
            steps.append(.previous)
        }
        return steps
    }

    /// Nil when no switch is open.
    public mutating func end(commit: Bool) -> AppSwitcherStep? {
        guard active else { return nil }
        active = false
        return commit ? .commit : .cancel
    }
}
