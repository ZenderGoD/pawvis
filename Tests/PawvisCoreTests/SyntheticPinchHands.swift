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

    /// Pointing as a webcam above the screen really sees it (measured on a
    /// recorded session): middle/ring/little curled TOWARD the camera, so
    /// their chains project nearly straight (joint angles read "extended")
    /// while the tips sit barely past the knuckles; the hand tips forward
    /// (tips below the knuckle line reads "pointed"); the thumb rests on the
    /// curled middle finger at ≈0.25 hand scales.
    static func pointingAsSeenByWebcam(wrist: Vec2 = Vec2(0.5, 0.7), scale: Double = 0.15,
                                       thumbGap: Double = 0.25) -> Hand {
        var hand = pointing(wrist: wrist, scale: scale)
        for finger in [Finger.middle, .ring, .little] {
            // Folded deep, as measured: the tip projects back near the wrist
            // (reach ≈ 0.2) while the chain still reads nearly straight.
            let mcp = hand[finger.mcp]!
            hand.setPoint(mcp.lerp(to: wrist, t: 0.3), for: finger.pip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.55), for: finger.dip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.8), for: finger.tip)
        }
        let thumbTip = hand[.middleTip]! + Vec2(-thumbGap, 0.0) * scale
        hand.setPoint(thumbTip, for: .thumbTip)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.72), for: .thumbIP)
        hand.setPoint(wrist.lerp(to: thumbTip, t: 0.45), for: .thumbMP)
        return hand
    }

    /// The same webcam-seen hand with the thumb pinching the listed fingers
    /// (the rest stay curled toward the camera).
    static func pinchingAsSeenByWebcam(_ fingers: Set<Finger>, gap: Double,
                                       wrist: Vec2 = Vec2(0.5, 0.7), scale: Double = 0.15) -> Hand {
        var hand = pinching(fingers, gap: gap, wrist: wrist, scale: scale)
        for finger in Set([Finger.middle, .ring, .little]).subtracting(fingers) {
            // Folded deep, as measured: the tip projects back near the wrist
            // (reach ≈ 0.2) while the chain still reads nearly straight.
            let mcp = hand[finger.mcp]!
            hand.setPoint(mcp.lerp(to: wrist, t: 0.3), for: finger.pip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.55), for: finger.dip)
            hand.setPoint(mcp.lerp(to: wrist, t: 0.8), for: finger.tip)
        }
        return hand
    }
}
