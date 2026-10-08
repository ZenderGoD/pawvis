import Foundation

/// Trackpad-style swipes from a hand held in a 3- or 4-finger pose: a flick
/// of the palm far enough, fast enough and mostly along one axis fires one
/// swipe, then a cooldown swallows the hand's return trip.
public struct SwipeDetector: Sendable {
    public struct Params: Equatable, Sendable {
        /// Screen-normalized palm travel inside `window` that counts as a flick.
        public var minDistance: Double
        public var window: TimeInterval
        /// Nothing fires for this long after a swipe.
        public var cooldown: TimeInterval
        /// The main axis must beat the other by this factor.
        public var dominance: Double
        /// Consecutive frames a pose must hold before it counts.
        public var enterFrames: Int

        public init(minDistance: Double, window: TimeInterval, cooldown: TimeInterval,
                    dominance: Double = 1.5, enterFrames: Int = 2) {
            self.minDistance = minDistance
            self.window = window
            self.cooldown = cooldown
            self.dominance = dominance
            self.enterFrames = enterFrames
        }
    }

    public var params: Params
    public private(set) var engagedCount: SwipeFingerCount?
    private var candidate: SwipeFingerCount?
    private var candidateFrames = 0
    private var samples: [(time: TimeInterval, point: Vec2)] = []
    private var cooldownUntil: TimeInterval = -.infinity

    public init(params: Params) {
        self.params = params
    }

    /// True while a swipe pose is held (the cursor stays frozen).
    public var isEngaged: Bool { engagedCount != nil }

    /// One frame: the hand's swipe pose (nil = none) and palm position.
    /// Returns the swipe that fired this frame, if any.
    public mutating func update(pose: SwipeFingerCount?, palm: Vec2?,
                                at time: TimeInterval) -> (SwipeFingerCount, SwipeDirection)? {
        if pose != engagedCount {
            if pose == candidate {
                candidateFrames += 1
            } else {
                candidate = pose
                candidateFrames = 1
            }
            if candidateFrames >= params.enterFrames {
                engagedCount = pose
                candidate = nil
                candidateFrames = 0
                samples.removeAll()
            }
        } else {
            candidate = nil
            candidateFrames = 0
        }
        guard let count = engagedCount, let palm else { return nil }
        guard time >= cooldownUntil else {
            // The return trip: whatever the hand does during the cooldown
            // must not count toward the next swipe once it ends.
            samples = [(time, palm)]
            return nil
        }
        samples.append((time, palm))
        samples.removeAll { time - $0.time > params.window }
        guard let first = samples.first else { return nil }
        let travel = palm - first.point
        let ax = abs(travel.x), ay = abs(travel.y)
        guard max(ax, ay) >= params.minDistance else { return nil }
        let direction: SwipeDirection
        if ax >= ay * params.dominance {
            direction = travel.x < 0 ? .left : .right
        } else if ay >= ax * params.dominance {
            direction = travel.y < 0 ? .up : .down
        } else {
            return nil
        }
        samples.removeAll()
        cooldownUntil = time + params.cooldown
        return (count, direction)
    }

    public mutating func reset() {
        engagedCount = nil
        candidate = nil
        candidateFrames = 0
        samples.removeAll()
        cooldownUntil = -.infinity
    }
}
