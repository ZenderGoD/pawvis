import Foundation

/// How many fingers a swipe pose holds up (the thumb is ignored).
public enum SwipeFingerCount: Int, Codable, CaseIterable, Sendable {
    case three = 3
    case four = 4
}

/// The pinch scheme's reads. Every distance is `pinchRatio(to:)` — thumb tip
/// to fingertip over hand scale — so they hold at any distance from the camera.
extension HandFeatures {
    /// Fingers whose tip sits closer to the thumb tip than `ratio`. A finger
    /// that reads curled into the palm never counts: a relaxed pointing hand
    /// rests its thumb against the curled middle finger, and that is not a
    /// pinch. Fingers with missing joints never count either.
    public func fingersPinched(below ratio: Double) -> Set<Finger> {
        Set(Finger.allCases.filter { finger in
            guard isCurled(finger) != true, let r = pinchRatio(to: finger) else { return false }
            return r < ratio
        })
    }

    /// The arming and pointing pose: the index finger extended. The other
    /// fingers don't matter — they may rest curled or join a pinch.
    public func isPointerPose() -> Bool {
        isExtended(.index) == true
    }

    /// Index, middle and ring extended: `.four` when the pinky is extended
    /// too, `.three` when it isn't. Nil for any other shape or missing joints.
    public func swipeFingerCount() -> SwipeFingerCount? {
        guard isExtended(.index) == true,
              isExtended(.middle) == true,
              isExtended(.ring) == true,
              let little = isExtended(.little) else { return nil }
        return little ? .four : .three
    }
}
