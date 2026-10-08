import Foundation

/// How many fingers a swipe pose holds up (the thumb is ignored).
public enum SwipeFingerCount: Int, Codable, CaseIterable, Sendable {
    case three = 3
    case four = 4
}

/// The pinch scheme's reads. Every distance is `pinchRatio(to:)` — thumb tip
/// to fingertip over hand scale — so they hold at any distance from the camera.
extension HandFeatures {
    /// Fingers whose tip sits closer to the thumb tip than `ratio`, by raw
    /// distance. Fingers with missing joints never count. (A pinching finger
    /// folds toward the thumb, so fold state can't gate a pinch; the engage
    /// threshold is what separates a real pinch, ≈0.05 measured, from a thumb
    /// resting on a curled finger, ≈0.22–0.30.)
    public func fingersPinched(below ratio: Double) -> Set<Finger> {
        Set(Finger.allCases.filter { finger in
            guard let r = activePinchRatio(to: finger) else { return false }
            return r < ratio
        })
    }

    /// A pinching finger reaches out to meet the thumb; a finger folded deep
    /// into the palm that the thumb merely rests on does not. Measured: thumb
    /// on the folded middle finger of a pointing hand → middle reach ≈0.13–0.25;
    /// real right-click pinches → ≈0.43–0.86.
    public static let pinchMinReach = 0.35

    /// `pinchRatio(to:)`, or +∞ (definitely not pinching) when the finger is
    /// folded too deep (by reach) to be the one pinching. (Joint angle can't
    /// gate this: a real pinching index measured as low as 0.6 rad — "curled"
    /// — mid-pinch.) Nil when joints are missing.
    public func activePinchRatio(to finger: Finger) -> Double? {
        guard let ratio = pinchRatio(to: finger) else { return nil }
        if let reach = reach(of: finger), reach < Self.pinchMinReach { return .infinity }
        return ratio
    }

    /// Fingers that may be closing into a pinch: inside `ratio`, by the
    /// same reach-gated distance as `fingersPinched` (a thumb resting on a
    /// finger folded deep into the palm is not on its way to a pinch). Joint
    /// angle can't gate this — an index closing on the thumb often reads
    /// curled. Callers rule out a whole fist separately.
    public func fingersApproaching(below ratio: Double) -> Set<Finger> {
        fingersPinched(below: ratio)
    }

    /// Up = raised by reach AND straight by joint angle. Reach alone reads a
    /// half-curled finger as up; the angle alone reads a finger curled toward
    /// the camera as up. Measured pointing index: reach ≈1.9, angle ≈3.0 rad.
    public func isUp(_ finger: Finger) -> Bool? {
        guard let raised = isRaised(finger), let straight = isExtended(finger) else { return nil }
        return raised && straight
    }

    /// The arming and pointing pose: the index finger up. The other fingers
    /// don't matter — they may rest curled or join a pinch.
    public func isPointerPose() -> Bool {
        isUp(.index) == true
    }

    /// Index, middle and ring raised (by reach): `.four` when the pinky is
    /// raised too, `.three` when it isn't. Nil for any other shape or missing
    /// joints.
    public func swipeFingerCount() -> SwipeFingerCount? {
        guard isUp(.index) == true,
              isUp(.middle) == true,
              isUp(.ring) == true,
              let little = isUp(.little) else { return nil }
        return little ? .four : .three
    }

    /// Closed: curled by joint angle (seen broadside) or folded by reach
    /// (curled toward the camera, where the angle reads straight).
    public func isClosed(_ finger: Finger) -> Bool {
        isCurled(finger) == true || isFolded(finger) == true
    }

    /// A fist: every finger closed.
    public func isClosedFist() -> Bool {
        Finger.allCases.allSatisfy { isClosed($0) }
    }

    /// Upstream's scroll pose — index and pinky up, middle and ring folded
    /// down — with "folded" also meaning folded by reach: a finger curled
    /// toward a webcam above the screen reads straight by joint angle.
    ///
    /// Index and pinky must be *up* (reach and angle): a pinky curled toward
    /// the camera reads straight by angle, which would turn a plain pointing
    /// hand into the scroll pose. And the thumb must be off the pinky: a
    /// thumb–pinky pinch (the app switcher) has the same finger shape.
    public func isScrollPoseFolded() -> Bool {
        isUp(.index) == true && isUp(.little) == true
            && isClosed(.middle) && isClosed(.ring)
            && (pinchRatio(to: .little) ?? 0) > Self.scrollThumbClearance
    }

    public static let scrollThumbClearance = 0.30

    /// The loosened hold check, as upstream's `isScrollPoseHeld`: the folded
    /// fingers may relax into the neutral band without ending the scroll.
    public func isScrollPoseFoldedHeld() -> Bool {
        // The thumb landing on the pinky ends it: that's the app switcher.
        (pinchRatio(to: .little) ?? 1) > Self.scrollThumbClearance
            && isUp(.index) == true && isUp(.little) == true
            && (isExtended(.middle) != true || isFolded(.middle) == true)
            && (isExtended(.ring) != true || isFolded(.ring) == true)
    }
}
