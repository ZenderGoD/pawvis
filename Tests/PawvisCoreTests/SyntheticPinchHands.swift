import Foundation
@testable import PawvisCore

/// Synthetic hands for the pinch scheme (see SyntheticHands.swift for the
/// coordinate conventions: normalized camera space, y down, wrist at
/// `wrist`, `scale` = wrist→middle knuckle).
extension SyntheticHand {
    /// Index up, middle/ring/little curled, thumb out to the side: the
    /// pointing pose that arms and moves the cursor.
    static func pointing(wrist: Vec2 = Vec2(0.5, 0.7), scale: Double = 0.15,
                         chirality: Hand.Chirality = .right,
                         confidence: Double = 1.0) -> Hand {
        build(pose: Pose(fingerDirs: relaxedDirs, curled: [.middle, .ring, .little],
                         thumbTipOffset: thumbExtendedOffset),
              wrist: wrist, scale: scale, chirality: chirality, confidence: confidence)
    }

    /// The pointing hand with the thumb tip in every listed finger's tip
    /// (`gap` in scale units: 0.1 = pinched, 1.0 = clearly open). Listed
    /// fingers are drawn straight toward the pinch point, like a real pinch;
    /// unlisted middle/ring/little stay curled, an unlisted index stays up.
    static func pinching(_ fingers: Set<Finger>, gap: Double,
                         wrist: Vec2 = Vec2(0.5, 0.7), scale: Double = 0.15,
                         chirality: Hand.Chirality = .right) -> Hand {
        var curled: Set<Finger> = [.middle, .ring, .little]
        curled.subtract(fingers)
        var hand = build(pose: Pose(fingerDirs: relaxedDirs, curled: curled,
                                    thumbTipOffset: thumbExtendedOffset),
                         wrist: wrist, scale: scale, chirality: chirality)
        let center = wrist + Vec2(-0.57, -1.30) * scale
        let thumbTip = center + Vec2(-gap / 2, 0) * scale
        hand.setPoint(thumbTip, for: .thumbTip)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.72), for: .thumbIP)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.45), for: .thumbMP)
        for (i, finger) in Finger.allCases.filter(fingers.contains).enumerated() {
            let tip = center + Vec2(gap / 2, Double(i) * 0.04) * scale
            let mcp = hand[finger.mcp]!
            hand.setPoint(tip, for: finger.tip)
            hand.setPoint(mcp.lerp(to: tip, t: 0.55), for: finger.pip)
            hand.setPoint(mcp.lerp(to: tip, t: 0.8), for: finger.dip)
        }
        return hand
    }

    /// Index, middle and ring up; pinky curled (`.three`) or up (`.four`).
    static func swipePose(_ count: SwipeFingerCount, wrist: Vec2 = Vec2(0.5, 0.7),
                          scale: Double = 0.15,
                          chirality: Hand.Chirality = .right) -> Hand {
        build(pose: Pose(fingerDirs: relaxedDirs,
                         curled: count == .three ? [.little] : [],
                         thumbTipOffset: thumbExtendedOffset),
              wrist: wrist, scale: scale, chirality: chirality)
    }

    /// Pointing, but the thumb rests against the curled middle finger — the
    /// way a relaxed pointing hand actually sits. Not a pinch.
    static func pointingThumbOnMiddle(wrist: Vec2 = Vec2(0.5, 0.7),
                                      scale: Double = 0.15) -> Hand {
        var hand = pointing(wrist: wrist, scale: scale)
        let middleTip = hand[.middleTip]!
        let thumbTip = middleTip + Vec2(-0.12, 0.02) * scale
        hand.setPoint(thumbTip, for: .thumbTip)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.72), for: .thumbIP)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.45), for: .thumbMP)
        return hand
    }
}
