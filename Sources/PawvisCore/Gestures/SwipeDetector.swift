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
        /// The hand must hold the pose this still (palm speed under
        /// `settleSpeed`, screen-normalized per second) for `settleTime`
        /// before flicks count — raising the hand into the pose is motion too.
        public var settleTime: TimeInterval
        public var settleSpeed: Double
        /// A settled pose survives the finger reading dropping out this long:
        /// a fast flick blurs the fingers while the palm stays tracked.
        public var exitGrace: TimeInterval

        public init(minDistance: Double, window: TimeInterval, cooldown: TimeInterval,
                    dominance: Double = 1.5, enterFrames: Int = 2,
                    settleTime: TimeInterval = 0.25, settleSpeed: Double = 0.5,
                    exitGrace: TimeInterval = 0.35) {
            self.minDistance = minDistance
            self.window = window
            self.cooldown = cooldown
            self.dominance = dominance
            self.enterFrames = enterFrames
            self.settleTime = settleTime
            self.settleSpeed = settleSpeed
            self.exitGrace = exitGrace
        }
    }

    public var params: Params
    public private(set) var engagedCount: SwipeFingerCount?
    private var candidate: SwipeFingerCount?
    private var candidateFrames = 0
    private var samples: [(time: TimeInterval, point: Vec2)] = []
    private var cooldownUntil: TimeInterval = -.infinity
    /// True once the hand has settled in the pose; cleared on every fire and
    /// pose change, so each flick starts from a held pose.
    private var settled = false
    private var stillSince: TimeInterval?
    private var lastPalm: (time: TimeInterval, point: Vec2)?
    private var poseLostSince: TimeInterval?
    /// When the flick that last fired began (its first sample), so the
    /// engine can put the cursor back where it was before the flick.
    public private(set) var lastFlickStart: TimeInterval?

    /// True during the post-swipe cooldown.
    public func isCoolingDown(at time: TimeInterval) -> Bool {
        time < cooldownUntil
    }

    public init(params: Params) {
        self.params = params
    }

    /// True while a swipe pose is held (the cursor stays frozen).
    public var isEngaged: Bool { engagedCount != nil }

    /// One frame: the hand's swipe pose (nil = none) and palm position.
    /// Returns the swipe that fired this frame, if any.
    public mutating func update(pose: SwipeFingerCount?, palm: Vec2?,
                                at time: TimeInterval) -> (SwipeFingerCount, SwipeDirection)? {
        if pose == nil, engagedCount != nil, settled {
            // Settled and mid-flick: a dropped finger reading is blur, not a
            // pose change — keep tracking the palm through the grace.
            poseLostSince = poseLostSince ?? time
            if time - (poseLostSince ?? time) > params.exitGrace {
                engagedCount = nil
                settled = false
                stillSince = nil
                samples.removeAll()
                poseLostSince = nil
                return nil
            }
        } else if pose != engagedCount {
            poseLostSince = nil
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
                settled = false
                stillSince = nil
            }
        } else {
            poseLostSince = nil
            candidate = nil
            candidateFrames = 0
        }
        guard let count = engagedCount, let palm else { return nil }
        let previous = lastPalm
        lastPalm = (time, palm)
        if !settled {
            let speed = previous.map { time > $0.time ? palm.distance(to: $0.point) / (time - $0.time) : 0 } ?? 0
            if speed < params.settleSpeed {
                stillSince = stillSince ?? time
                if time - (stillSince ?? time) >= params.settleTime {
                    settled = true
                    samples = [(time, palm)]
                }
            } else {
                stillSince = nil
            }
            return nil
        }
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
        lastFlickStart = first.time
        samples.removeAll()
        cooldownUntil = time + params.cooldown
        settled = false
        stillSince = nil
        return (count, direction)
    }

    public mutating func reset() {
        engagedCount = nil
        candidate = nil
        candidateFrames = 0
        samples.removeAll()
        cooldownUntil = -.infinity
        settled = false
        stillSince = nil
        lastPalm = nil
        poseLostSince = nil
    }
}
