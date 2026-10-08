# Pinch Gesture Control Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn a fork of Pawvis into "Camera Controls": index fingertip drives the cursor, thumb pinches click / right-click / scroll, 3- and 4-finger flicks act as trackpad swipes, thumb–pinky pinch drives ⌘Tab.

**Architecture:** Import Pawvis (Swift package: `PawvisCore` pure logic + `Pawvis` menu-bar app) into this repo with history. Replace the open-hand/finger-dip control scheme *inside* the existing `GestureEngine` (keeping its hard-won slot tracking, grace periods, auto-reach, debounce and press machinery) and add small pure, unit-tested units for the new behaviour: pinch/pose reads, `PointerAnchor`, `SwipeDetector`, `PinchLatch`, `AppSwitcherTracker`, `TwoHandZoom`. The app layer maps the new engine events to actions.

**Tech Stack:** Swift 6 toolchain (language mode 5), SwiftPM, XCTest, AppKit/SwiftUI, Apple Vision, CoreGraphics `CGEvent`. macOS 14+. Verified toolchain: Swift 6.4 / Xcode 27.

**Spec:** `docs/superpowers/specs/2026-10-08-pinch-gesture-control-design.md`

## Global Constraints

- App name **Camera Controls**, bundle ID `com.cameracontrols.CameraControls`; must never collide with an installed Pawvis.
- Self-updater must be disabled (it would replace the fork with upstream Pawvis).
- Module/target names stay `Pawvis` / `PawvisCore` (keeps upstream cherry-picks cheap); only user-facing identity changes.
- `swift test` must be green at the end of every task.
- Pointer = index fingertip. Left = thumb–index pinch. Right = thumb–middle pinch. Scroll = thumb+index+middle pinch, both axes. Look Up = thumb–ring pinch. App switcher = thumb–pinky pinch. 3 fingers = index+middle+ring up; 4 fingers = all four up.
- Pointing vs swiping is decided by pose: a swipe pose freezes the cursor.
- Every path that stops tracking or loses the hand must release mouse buttons and the held ⌘ key.
- Voice control, theremin, custom/trained gestures stay working.

## Review Focus

1. **Forming the three-tip scroll pinch must not click** — index usually closes before middle. Covered by the deferred-press design (Task 4, test `testThreeTipScrollFromPointingDoesNotClick`).
2. **A relaxed pointing hand with the thumb resting against the curled middle finger must not freeze the cursor or click.** Covered by curled-finger exclusion (Task 2 `testThumbRestingOnCurledMiddleIsNotAPinch`, Task 4 `testThumbRestingOnCurledMiddleKeepsCursorMoving`).
3. **The held ⌘ of the app switcher must always come up** — on tracking stop, hand loss beyond grace, and settings changes. Task 6 `testForceReleaseCancelsAppSwitcher`, `testHandLossCancelsAppSwitcher`; Task 8 routes `forceRelease` output through the same dispatcher as frame events.
4. **No cursor jump when a pinch opens** — the fingertip springs away from the thumb on release. Task 3 `PointerAnchor` tests + Task 4 `testReleasingPinchDoesNotJumpCursor`.
5. **The criss-cross tracking-off wave (two splayed open hands) must not fire 4-finger swipes.** Task 5 `testCrissCrossWaveDoesNotSwipe`.

---

## File Structure

| File | Responsibility |
|---|---|
| `Sources/PawvisCore/Hands/PinchPose.swift` (new) | `SwipeFingerCount`; `HandFeatures` pinch/pose reads |
| `Sources/PawvisCore/Gestures/PointerAnchor.swift` (new) | Freeze cursor during pinch approach; jump-free hand-back |
| `Sources/PawvisCore/Gestures/SwipeDetector.swift` (new) | Pose-debounced flick detection |
| `Sources/PawvisCore/Gestures/PinchLatch.swift` (new) | Hysteretic, debounced on/off for non-button pinches |
| `Sources/PawvisCore/Gestures/AppSwitcherTracker.swift` (new) | ⌘Tab begin/step/commit/cancel logic |
| `Sources/PawvisCore/Gestures/TwoHandZoom.swift` (new) | Two-hand pinch spread → zoom steps |
| `Sources/PawvisCore/Gestures/GestureEvents.swift` | New event cases + overlay flag |
| `Sources/PawvisCore/Gestures/GestureConfig.swift` | Pinch defaults, new tunables |
| `Sources/PawvisCore/Gestures/GestureEngine.swift` | Wire everything; deferred press |
| `Sources/PawvisCore/Config/SwipeSettings.swift` (new) | Swipe slot → `GestureAction` map |
| `Sources/PawvisCore/Config/PawvisSettings.swift` | Add `swipes` |
| `Sources/Pawvis/Control/AppSwitcherController.swift` (new) | Holds ⌘ across frames, posts Tab/⇧Tab/Esc |
| `Sources/Pawvis/App/PawvisController.swift` | Single event dispatcher; natural scroll |
| `Sources/Pawvis/Control/MouseController.swift` | Ignore new non-mouse events |
| `Sources/Pawvis/Control/GestureActionRunner.swift` | `press(_ chord:)` passthrough |
| `Sources/Pawvis/App/GestureEval.swift` | Print new events for tuning |
| `Sources/Pawvis/UI/SettingsView.swift`, `GestureGuideView.swift`, `WelcomeView.swift` | New copy, swipe pickers, hide practice/update |
| `Sources/Pawvis/Update/UpdateChecker.swift` | Disabled |
| `scripts/make_app.sh`, `Makefile`, `README.md` | Identity |
| `Tests/PawvisCoreTests/SyntheticPinchHands.swift` (new) | Pinch-scheme synthetic hands |
| `Tests/PawvisCoreTests/PinchPoseTests.swift`, `PointerAnchorTests.swift`, `SwipeDetectorTests.swift`, `PinchLatchTests.swift`, `AppSwitcherTrackerTests.swift`, `TwoHandZoomTests.swift`, `PinchEngineTests.swift`, `SwipeSettingsTests.swift` (new) | Tests |

---

### Task 1: Import the fork and give it its own identity

**Files:**
- Modify: whole repo (merge), `scripts/make_app.sh`, `Makefile`, `README.md`, `Sources/Pawvis/Update/UpdateChecker.swift`, `Sources/Pawvis/UI/SettingsView.swift:1019`

**Interfaces:**
- Produces: a building fork where `make app` yields `build/Camera Controls.app` with bundle ID `com.cameracontrols.CameraControls`.

- [ ] **Step 1: Branch and merge upstream with history**

```bash
cd /Users/bishalbanerjee/.t3/projects/camera-controls
git checkout -b pinch-control
git remote add upstream https://github.com/alexandriax/pawvis.git
git fetch upstream main
git merge upstream/main --allow-unrelated-histories --no-edit || true
```
Expected: conflict only in `README.md` (both sides added it).

- [ ] **Step 2: Resolve README** — take upstream's README and prepend a fork notice:

```bash
git checkout --theirs README.md
```
Then insert at the very top of `README.md`:
```markdown
> **Camera Controls** is a fork of [Pawvis](https://github.com/alexandriax/pawvis) (MIT) that replaces
> the open-hand controls with thumb pinches: the index fingertip is the cursor, thumb–index clicks,
> thumb–middle right-clicks, thumb+index+middle scrolls, 3/4-finger flicks are trackpad swipes and
> thumb–pinky is ⌘Tab. See `docs/superpowers/specs/2026-10-08-pinch-gesture-control-design.md`.
> The rest of this README describes upstream Pawvis.

```
```bash
git add README.md && git commit --no-edit
```

- [ ] **Step 3: Verify baseline builds and tests**

Run: `swift build 2>&1 | tail -2 && swift test 2>&1 | grep -E "Executed .* tests" | tail -1`
Expected: `Build complete!` and `Executed 733 tests, with 0 failures`.

- [ ] **Step 4: New identity in `scripts/make_app.sh`**

Change these lines:
```bash
APP="build/Camera Controls.app"
```
```xml
    <key>CFBundleName</key><string>Camera Controls</string>
    <key>CFBundleDisplayName</key><string>Camera Controls</string>
    <key>CFBundleIdentifier</key><string>com.cameracontrols.CameraControls</string>
```
and in the three usage strings replace the leading word `Pawvis` with `Camera Controls`. Every other `$APP` use is already quoted-safe? Check with `grep -n '\$APP' scripts/make_app.sh` and wrap any unquoted `$APP` in double quotes (the new name has a space). In `Makefile` change `open build/Pawvis.app` to `open "build/Camera Controls.app"`.

- [ ] **Step 5: Disable the self-updater**

In `Sources/Pawvis/Update/UpdateChecker.swift`, add inside `UpdateChecker`:
```swift
    /// Camera Controls is a fork: upstream Pawvis releases must never
    /// replace it, so every check is a no-op.
    static let isEnabled = false
```
and make the first line of `checkIfDue()` and of the manual check function(s) (find them with `grep -n "func check" Sources/Pawvis/Update/UpdateChecker.swift`):
```swift
        guard Self.isEnabled else { return }
```
In `Sources/Pawvis/UI/SettingsView.swift`, delete the line `UpdateSection(updater: updater)` (≈line 1019). If `updater` becomes unused in `AboutTab`, leave the property (it's injected) — the compiler won't warn on stored properties.

- [ ] **Step 6: Build the app and check identity**

Run:
```bash
make app && plutil -p "build/Camera Controls.app/Contents/Info.plist" | grep -E "CFBundleIdentifier|CFBundleName"
```
Expected: `com.cameracontrols.CameraControls` and `Camera Controls`.
Run `swift test 2>&1 | grep -E "Executed .* tests" | tail -1` → 0 failures (UpdateTests test pure version logic, not the disabled checker; if any test exercises `checkIfDue`, delete that test — it covers removed behaviour).

- [ ] **Step 7: Commit**

```bash
git add -A && git commit -m "chore: rebrand fork as Camera Controls and disable upstream self-updater"
```

---

### Task 2: Pinch and pose reads

**Files:**
- Create: `Sources/PawvisCore/Hands/PinchPose.swift`
- Create: `Tests/PawvisCoreTests/SyntheticPinchHands.swift`
- Test: `Tests/PawvisCoreTests/PinchPoseTests.swift`

**Interfaces:**
- Consumes: `HandFeatures.pinchRatio(to:)`, `isExtended(_:)`, `isCurled(_:)` (existing).
- Produces:
  - `public enum SwipeFingerCount: Int, Codable, CaseIterable, Sendable { case three = 3, four = 4 }`
  - `HandFeatures.fingersPinched(below: Double) -> Set<Finger>` (excludes curled fingers)
  - `HandFeatures.isPointerPose() -> Bool`
  - `HandFeatures.swipeFingerCount() -> SwipeFingerCount?`
  - Test helpers `SyntheticHand.pointing(...)`, `.pinching(_:gap:...)`, `.swipePose(_:...)`, `.pointingThumbOnMiddle(...)`

- [ ] **Step 1: Synthetic hands** — create `Tests/PawvisCoreTests/SyntheticPinchHands.swift`:

```swift
import Foundation
@testable import PawvisCore

/// Synthetic hands for the pinch scheme (see SyntheticHands.swift for the
/// coordinate conventions: normalized camera space, y down, wrist at
/// `wrist`, `scale` = wrist→middle knuckle).
extension SyntheticHand {
    /// Index up, middle/ring/little curled, thumb out to the side: the
    /// pointing pose that arms and moves the cursor.
    static func pointing(wrist: Vec2 = Vec2(0.5, 0.7), scale: Double = 0.15,
                         chirality: Hand.Chirality = .right) -> Hand {
        build(pose: Pose(fingerDirs: relaxedDirs, curled: [.middle, .ring, .little],
                         thumbTipOffset: thumbExtendedOffset),
              wrist: wrist, scale: scale, chirality: chirality)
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
```

- [ ] **Step 2: Write failing tests** — `Tests/PawvisCoreTests/PinchPoseTests.swift`:

```swift
import XCTest
@testable import PawvisCore

final class PinchPoseTests: XCTestCase {
    private func features(_ hand: Hand) -> HandFeatures {
        HandFeatures(hand: hand)!
    }

    func testPointingIsPointerPoseWithNoPinch() {
        let f = features(SyntheticHand.pointing())
        XCTAssertTrue(f.isPointerPose())
        XCTAssertNil(f.swipeFingerCount())
        XCTAssertEqual(f.fingersPinched(below: 0.7), [])
    }

    func testSingleFingerPinches() {
        for finger in Finger.allCases {
            let f = features(SyntheticHand.pinching([finger], gap: 0.1))
            XCTAssertEqual(f.fingersPinched(below: 0.35), [finger], "\(finger)")
        }
    }

    func testThreeTipPinch() {
        let f = features(SyntheticHand.pinching([.index, .middle], gap: 0.1))
        XCTAssertEqual(f.fingersPinched(below: 0.35), [.index, .middle])
    }

    func testOpenPinchIsNotPinched() {
        let f = features(SyntheticHand.pinching([.index], gap: 1.0))
        XCTAssertEqual(f.fingersPinched(below: 0.5), [])
    }

    func testPinchIsScaleInvariant() {
        let near = features(SyntheticHand.pinching([.index], gap: 0.1, scale: 0.25))
        let far = features(SyntheticHand.pinching([.index], gap: 0.1, scale: 0.06))
        XCTAssertEqual(near.fingersPinched(below: 0.35), [.index])
        XCTAssertEqual(far.fingersPinched(below: 0.35), [.index])
    }

    func testThumbRestingOnCurledMiddleIsNotAPinch() {
        let f = features(SyntheticHand.pointingThumbOnMiddle())
        XCTAssertEqual(f.isCurled(.middle), true)
        XCTAssertLessThan(f.pinchRatio(to: .middle)!, 0.35) // close…
        XCTAssertEqual(f.fingersPinched(below: 0.7), [])    // …but curled
    }

    func testSwipePoses() {
        XCTAssertEqual(features(SyntheticHand.swipePose(.three)).swipeFingerCount(), .three)
        XCTAssertEqual(features(SyntheticHand.swipePose(.four)).swipeFingerCount(), .four)
    }

    func testFistIsNeitherPointerNorSwipe() {
        let f = features(SyntheticHand.fist())
        XCTAssertFalse(f.isPointerPose())
        XCTAssertNil(f.swipeFingerCount())
    }
}
```

- [ ] **Step 3: Run to see it fail**

Run: `swift test --filter PinchPoseTests 2>&1 | tail -5`
Expected: compile errors `value of type 'HandFeatures' has no member 'fingersPinched'` / `cannot find type 'SwipeFingerCount'`.

- [ ] **Step 4: Implement** — `Sources/PawvisCore/Hands/PinchPose.swift`:

```swift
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
```

- [ ] **Step 5: Run tests**

Run: `swift test --filter PinchPoseTests 2>&1 | tail -3`
Expected: `Executed 8 tests, with 0 failures`. If `testThumbRestingOnCurledMiddleIsNotAPinch`'s first assertion fails (middle not curled in the synthetic), the helper is wrong, not the feature — adjust the helper's thumb offset, never the assertion that the curled finger is excluded.

- [ ] **Step 6: Commit**

```bash
git add Sources/PawvisCore/Hands/PinchPose.swift Tests/PawvisCoreTests/SyntheticPinchHands.swift Tests/PawvisCoreTests/PinchPoseTests.swift
git commit -m "feat(core): pinch and swipe pose reads"
```

---

### Task 3: PointerAnchor

**Files:**
- Create: `Sources/PawvisCore/Gestures/PointerAnchor.swift`
- Test: `Tests/PawvisCoreTests/PointerAnchorTests.swift`

**Interfaces:**
- Produces: `public struct PointerAnchor` with `init(decaySeconds: TimeInterval = 0.35)`, `isFrozen: Bool`, `mutating freeze(at: Vec2)`, `mutating unfreeze(raw: Vec2, at: TimeInterval)`, `mutating holdOffset(at: TimeInterval)`, `point(raw: Vec2, at: TimeInterval) -> Vec2`, `mutating reset()`.

- [ ] **Step 1: Failing tests** — `Tests/PawvisCoreTests/PointerAnchorTests.swift`:

```swift
import XCTest
@testable import PawvisCore

final class PointerAnchorTests: XCTestCase {
    func testUnfrozenFollowsRaw() {
        let a = PointerAnchor()
        XCTAssertEqual(a.point(raw: Vec2(0.3, 0.4), at: 1), Vec2(0.3, 0.4))
    }

    func testFrozenHoldsFirstPin() {
        var a = PointerAnchor()
        a.freeze(at: Vec2(0.5, 0.5))
        a.freeze(at: Vec2(0.9, 0.9))
        XCTAssertTrue(a.isFrozen)
        XCTAssertEqual(a.point(raw: Vec2(0.1, 0.1), at: 1), Vec2(0.5, 0.5))
    }

    func testUnfreezeStartsAtPinThenFadesToRaw() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 10)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10).x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10.2).x, 0.55, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 10.4).x, 0.6, accuracy: 1e-9)
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 11).x, 0.6, accuracy: 1e-9)
    }

    func testRawMovementAfterUnfreezeIsRelative() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 0)
        // Hand moves +0.1 instantly: cursor moves +0.1 from the pin.
        XCTAssertEqual(a.point(raw: Vec2(0.7, 0.5), at: 0).x, 0.6, accuracy: 1e-9)
    }

    func testHoldOffsetPausesDecay() {
        var a = PointerAnchor(decaySeconds: 0.4)
        a.freeze(at: Vec2(0.5, 0.5))
        a.unfreeze(raw: Vec2(0.6, 0.5), at: 0)
        a.holdOffset(at: 0.2)   // offset is now half: -0.05
        a.holdOffset(at: 5.0)   // held: still -0.05, clock restarts here
        XCTAssertEqual(a.point(raw: Vec2(0.6, 0.5), at: 5.0).x, 0.55, accuracy: 1e-9)
    }

    func testResetClearsEverything() {
        var a = PointerAnchor()
        a.freeze(at: Vec2(0.5, 0.5))
        a.reset()
        XCTAssertFalse(a.isFrozen)
        XCTAssertEqual(a.point(raw: Vec2(0.2, 0.2), at: 0), Vec2(0.2, 0.2))
    }
}
```

- [ ] **Step 2: Run to see it fail**

Run: `swift test --filter PointerAnchorTests 2>&1 | tail -3` → `cannot find 'PointerAnchor' in scope`.

- [ ] **Step 3: Implement** — `Sources/PawvisCore/Gestures/PointerAnchor.swift`:

```swift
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
    }

    /// Stop the offset fading (a press is being dragged: drifting the cursor
    /// under a held button would move what is being dragged). Keeps whatever
    /// part of the offset is left.
    public mutating func holdOffset(at time: TimeInterval) {
        offset = offset * remainingFraction(at: time)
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
    }

    private func remainingFraction(at time: TimeInterval) -> Double {
        guard decaySeconds > 0 else { return 0 }
        return min(max(1 - (time - offsetSince) / decaySeconds, 0), 1)
    }
}
```

- [ ] **Step 4: Run tests** — `swift test --filter PointerAnchorTests 2>&1 | tail -3` → `Executed 6 tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add Sources/PawvisCore/Gestures/PointerAnchor.swift Tests/PawvisCoreTests/PointerAnchorTests.swift
git commit -m "feat(core): PointerAnchor holds the cursor through pinches"
```

---

### Task 4: Engine — pointer, pinch clicks, deferred press, three-tip scroll

**Files:**
- Modify: `Sources/PawvisCore/Gestures/GestureConfig.swift`
- Modify: `Sources/PawvisCore/Gestures/GestureEngine.swift`
- Modify: `Sources/Pawvis/UI/SettingsView.swift`, `Sources/Pawvis/UI/GestureGuideView.swift`, `Sources/Pawvis/UI/MenuContentView.swift`, `Sources/Pawvis/App/SelfTest.swift` (rename `.openHand` → `.pointer` only)
- Test: `Tests/PawvisCoreTests/PinchEngineTests.swift`; migrate existing engine tests

**Interfaces:**
- Consumes: Task 2 reads, Task 3 `PointerAnchor`.
- Produces: `ControlTrigger.pointer` (replaces `.openHand`, raw value `"pointer"`); `GestureConfig.pinchApproachMargin: Double` (0.20); engine semantics below, used by Tasks 5–7.

- [ ] **Step 1: Failing engine tests** — `Tests/PawvisCoreTests/PinchEngineTests.swift`:

```swift
import XCTest
@testable import PawvisCore

/// Drives the engine with the pinch scheme's synthetic hands at 30 fps.
final class PinchEngineTests: XCTestCase {
    private var engine: GestureEngine!
    private var t: TimeInterval = 0

    override func setUp() {
        engine = GestureEngine(config: .default)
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

    private func arm() { feed(SyntheticHand.pointing(), frames: 6) }

    private func downs(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonDown(let b, _, _) = $0 { return b } else { return nil } }
    }
    private func ups(_ e: [GestureEvent]) -> [MouseButton] {
        e.compactMap { if case .buttonUp(let b, _, _) = $0 { return b } else { return nil } }
    }
    private func lastMove(_ e: [GestureEvent]) -> Vec2? {
        e.reversed().lazy.compactMap { if case .move(let p) = $0 { return p } else { return nil } }.first
    }

    func testDefaults() {
        let c = GestureConfig.default
        XCTAssertEqual(c.controlTrigger, .pointer)
        XCTAssertEqual(c.pointerSource, .indexTip)
        XCTAssertEqual(c.rightClickFinger, .middle)
        XCTAssertEqual(c.scrollAxes, .both)
        XCTAssertEqual(c.engageRatio, c.pinchEngageRatio)
    }

    func testFistDoesNotArmPointingDoes() {
        XCTAssertNil(lastMove(feed(SyntheticHand.fist(), frames: 10)))
        let e = feed(SyntheticHand.pointing(), frames: 6)
        XCTAssertNotNil(lastMove(e))
    }

    func testIndexPinchClicks() {
        arm()
        let down = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 4)
        let up = feed(SyntheticHand.pointing(), frames: 4)
        let all = down + up
        XCTAssertEqual(downs(all), [.left])
        XCTAssertEqual(ups(all), [.left])
    }

    func testMiddlePinchRightClicks() {
        arm()
        let all = feed(SyntheticHand.pinching([.middle], gap: 0.1), frames: 4)
            + feed(SyntheticHand.pointing(), frames: 4)
        XCTAssertEqual(downs(all), [.right])
        XCTAssertEqual(ups(all), [.right])
    }

    func testHeldPinchAnnouncesAfterTapWindow() {
        arm()
        // Held still past dragStartDelay (0.30 s ≈ 9 frames): the down is sent
        // while still held (long-press works), before any release.
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 14)
        XCTAssertEqual(downs(e), [.left])
        XCTAssertEqual(ups(e), [])
    }

    func testThreeTipScrollFromPointingDoesNotClick() {
        arm()
        // Index closes first (the realistic order), middle joins 2 frames later.
        var e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 3)
        e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1), frames: 4)
        // Move the pinched hand up: scrolls.
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1,
                                             wrist: Vec2(0.5, 0.7 - Double(i) * 0.02)))
        }
        e += feed(SyntheticHand.pointing(wrist: Vec2(0.5, 0.58)), frames: 4)
        XCTAssertEqual(downs(e), [], "forming the scroll pinch must not click")
        XCTAssertTrue(e.contains { if case .scroll = $0 { return true } else { return false } })
    }

    func testScrollIsTwoAxis() {
        arm()
        var e = feed(SyntheticHand.pinching([.index, .middle], gap: 0.1), frames: 4)
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.index, .middle], gap: 0.1,
                                             wrist: Vec2(0.5 + Double(i) * 0.02, 0.7)))
        }
        let dx = e.reduce(0.0) { if case .scroll(let x, _) = $1 { return $0 + x } else { return $0 } }
        XCTAssertNotEqual(dx, 0)
    }

    func testCursorFollowsIndexTip() {
        arm()
        let a = lastMove(feed(SyntheticHand.pointing(wrist: Vec2(0.4, 0.7)), frames: 15))!
        let b = lastMove(feed(SyntheticHand.pointing(wrist: Vec2(0.6, 0.7)), frames: 15))!
        XCTAssertGreaterThan(b.x, a.x)
    }

    func testReleasingPinchDoesNotJumpCursor() {
        arm()
        feed(SyntheticHand.pointing(), frames: 20)
        let e = feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 4)
            + feed(SyntheticHand.pointing(), frames: 2)
        // Any move in the first frames after release stays within a small
        // step of the press point.
        guard case .buttonUp(_, let upAt, _)? = e.first(where: {
            if case .buttonUp = $0 { return true } else { return false } }) else {
            return XCTFail("no click")
        }
        if let move = lastMove(e) {
            XCTAssertLessThan(move.distance(to: upAt), 0.02)
        }
    }

    func testThumbRestingOnCurledMiddleKeepsCursorMoving() {
        feed(SyntheticHand.pointingThumbOnMiddle(), frames: 6)
        let a = lastMove(feed(SyntheticHand.pointingThumbOnMiddle(wrist: Vec2(0.4, 0.7)), frames: 15))
        let b = lastMove(feed(SyntheticHand.pointingThumbOnMiddle(wrist: Vec2(0.6, 0.7)), frames: 15))
        XCTAssertNotNil(a); XCTAssertNotNil(b)
        XCTAssertGreaterThan(b!.x, a!.x)
        XCTAssertEqual(downs(feed(SyntheticHand.pointingThumbOnMiddle(), frames: 10)), [])
    }

    func testForceReleaseWithUnannouncedPressSendsNothing() {
        arm()
        feed(SyntheticHand.pinching([.index], gap: 0.1), frames: 3)
        XCTAssertEqual(engine.forceRelease(at: t), [])
    }
}
```

- [ ] **Step 2: Run to see it fail** — `swift test --filter PinchEngineTests 2>&1 | tail -5` → compile error `type 'ControlTrigger' has no member 'pointer'`.

- [ ] **Step 3: `GestureConfig.swift` changes**

1. In `ControlTrigger`, replace `case openHand` with:
```swift
    /// Raise your index finger to take control; close the hand into a fist
    /// for a moment to let go. Keeps a hand that is merely visible (resting,
    /// typing) from dragging the cursor around. Default.
    case pointer
```
and its `displayName` case with `case .pointer: return "Index finger up"`.
2. `public var controlTrigger: ControlTrigger = .pointer`
3. Delete `public static let dipEngageFactor = 1.5` and replace the click-detection block's computed properties with:
```swift
    public var engageRatio: Double { pinchEngageRatio }
    public var releaseRatio: Double { engageRatio + pinchReleaseHysteresis }
```
   Set `public var pinchEngageRatio: Double = 0.35` (doc: "Thumb-tip to fingertip distance, in hand scales, below which a pinch engages. Higher = a looser pinch clicks.") and `public var pinchReleaseHysteresis: Double = 0.12`. Delete `pinchReleaseRatio`. Replace `rightEngageRatio`/`middleEngageRatio` bodies with `engageRatio` and `rightReleaseRatio`/`middleReleaseRatio` with `releaseRatio`.
4. `public var rightClickFinger: Finger = .middle`, `public var scrollAxes: ScrollAxes = .both`, `public var pointerSource: PointerSource = .indexTip`.
5. Add after the scroll block:
```swift
    // MARK: Pinch approach
    /// The cursor freezes while any (uncurled) fingertip is within
    /// `releaseRatio + pinchApproachMargin` of the thumb, so closing a pinch
    /// can't drag the cursor off its target. See `PointerAnchor`.
    public var pinchApproachMargin: Double = 0.20
```
6. In the decoder: clamp `pinchEngageRatio` to `0.20...0.60`, `pinchReleaseHysteresis` to `0...0.3`; add `pinchApproachMargin` to `CodingKeys` and decode with `.clamped(to: 0...0.5)`.
7. Fix all compile errors from removed names: `grep -rn "dipEngageFactor\|pinchReleaseRatio\|\.openHand" Sources Tests` — rename `.openHand` → `.pointer` everywhere in `Sources/`; for tests see Step 6.

- [ ] **Step 4: `GestureEngine.swift` changes** (apply in order; the line anchors are function names)

a. **State.** Add next to `private var scroll = ScrollState()`:
```swift
    private var pointerAnchor = PointerAnchor()
```
Add `var announced = false` to `PressState` with the doc comment: `/// Whether the buttonDown has been posted. A pinch press is held back until it is clearly a click, a drag or a long-press, so a pinch that grows into the three-tip scroll never clicks.`

b. **`init` and `reset`.** In `init`: `self.armed = config.controlTrigger == .anyHand` stays. In `reset()` add `pointerAnchor.reset()`. Replace every `.openHand` with `.pointer` in the file (didSet, `pickPrimary`, `process`, `updateTrigger`, `handleNoHands`).

c. **Primary preference** in `process` (the block "While waiting for the trigger, prefer whichever hand is showing it"): replace both `isOpenHand()` calls with `isPointerPose()`. Same in `pickPrimary` (`armFeatures(of: primary.hand)?.isOpenHand() != true` → `isPointerPose() != true`).

d. **Trigger.** In `updateTrigger`:
   - armed branch: replace `let pressing = press != nil || leftButton.engaged || rightButton.engaged || middleButton.engaged` with
```swift
            let pressing = press != nil || leftButton.engaged || rightButton.engaged
                || middleButton.engaged || scroll.active
```
     and replace `features.curledFingerCount() >= 3` with `(features.isFist() || features.isClosedHand())`.
   - disarmed branch: replace `armFeatures(of: hand)?.isOpenHand() == true` with `armFeatures(of: hand)?.isPointerPose() == true`.
   - Change `private static let triggerArmFrames = 3` to `4` (≈0.13 s, spec's ~150 ms).

e. **Ratios and confidence.**
```swift
    private func clickRatio(_ features: HandFeatures?) -> Double? {
        features?.pinchRatio(to: .index)
    }

    private func engageConfident(_ hand: Hand) -> Bool {
        [HandJoint.thumbTip, .indexTip].allSatisfy {
            hand.confidence(for: $0) >= Self.engageConfidenceFloor
        }
    }

    private func rightRatio(_ features: HandFeatures?) -> Double? {
        guard let features, let finger = activeRightClickFinger else { return nil }
        return features.pinchRatio(to: finger)
    }

    private func dipEngageConfident(_ finger: Finger, _ hand: Hand) -> Bool {
        [HandJoint.thumbTip, finger.tip].allSatisfy {
            hand.confidence(for: $0) >= Self.engageConfidenceFloor
        }
    }
```
   Make `activeMiddleClickFinger` return `nil` unconditionally with the comment `// The pinch scheme has no middle button: thumb–middle is right-click.`

f. **Engage blockers.** Add:
```swift
    /// The other finger of the three-tip scroll pinch is closing too: neither
    /// button may engage, so the scroll pinch wins (curled fingers excluded —
    /// see `fingersPinched`).
    private func pinchCrowded(by other: Finger, _ features: HandFeatures?) -> Bool {
        features?.fingersPinched(below: config.releaseRatio).contains(other) ?? false
    }

    /// A finger curled into the palm is resting, not pinching.
    private func fingerCurled(_ finger: Finger, _ features: HandFeatures?) -> Bool {
        features?.isCurled(finger) == true
    }

    private func pinchApproaching(_ features: HandFeatures?) -> Bool {
        guard let features else { return false }
        return !features.fingersPinched(
            below: config.releaseRatio + config.pinchApproachMargin)
            .intersection([.index, .middle, .ring]).isEmpty
    }
```
   In step 6 of `process`, add to the left button's `blocked:` `|| pinchCrowded(by: .middle, features) || fingerCurled(.index, features)` and to the right button's `blocked:` `|| pinchCrowded(by: .index, features) || fingerCurled(.middle, features)`. Delete both `scrollPoseBlocksDip(...)` terms and the `scrollPoseBlocksDip` function.

g. **Deferred press.** Replace `beginPress`'s last two lines with:
```swift
        press = PressState(button: button, downAt: pos, downTime: time, clickCount: clickCount)
```
   (no event). Add:
```swift
    private func announce(_ p: inout PressState, events: inout [GestureEvent]) {
        guard !p.announced else { return }
        p.announced = true
        events.append(.buttonDown(p.button, at: p.downAt, clickCount: p.clickCount))
    }
```
   In `endPress`, before `events.append(.buttonUp(...))`:
```swift
        var p = p
        announce(&p, events: &events)
```
   In `forceRelease`, change `if let p = press {` to `if let p = press, p.announced {`.
   In step 5's press branch, replace the opening `} else if var p = press {` body start with:
```swift
            } else if var p = press {
                let wouldDrag = p.dragging
                    || clamped.distance(to: p.downAt) >= dragThreshold(for: p, at: frame.time)
                if wouldDrag || frame.time - p.downTime >= config.dragStartDelay {
                    announce(&p, events: &events)
                    press = p
                }
                if wouldDrag {
```
   and keep the existing drag body (`p.dragging = true; press = p; …`) inside `if wouldDrag { … }`, deleting the old `if p.dragging || clamped.distance… {` line it replaces. Also, at the end of `process` (just before step 7 "Fit the interaction box"), add a time-only announce so a still hand whose pointer went missing still long-presses:
```swift
        if var p = press, !p.announced, frame.time - p.downTime >= config.dragStartDelay {
            announce(&p, events: &events)
            press = p
        }
```

h. **Three-tip scroll.** Replace `updateScroll`'s middle guard and pose checks:
```swift
        // An announced press owns the hand; an unannounced one may still turn
        // out to be the first finger of the scroll pinch.
        if let p = press, p.announced {
            scroll.engageFrames = 0
            return
        }
        guard let features else {
            scroll.engageFrames = 0
            scroll.releaseFrames = 0
            return
        }
        let both: Set<Finger> = [.index, .middle]
        if scroll.active {
            scroll.engageFrames = 0
            guard !both.isSubset(of: features.fingersPinched(below: config.releaseRatio)) else {
                scroll.releaseFrames = 0
                return
            }
            scroll.releaseFrames += 1
            guard scroll.releaseFrames >= config.pinchDebounceFrames else { return }
            scroll = ScrollState()
        } else {
            scroll.releaseFrames = 0
            guard both.isSubset(of: features.fingersPinched(below: config.engageRatio)) else {
                scroll.engageFrames = 0
                return
            }
            scroll.engageFrames += 1
            guard scroll.engageFrames >= config.pinchDebounceFrames else { return }
            // The pinch that started first was never announced: drop it
            // silently. Its button stays engaged, so it can't re-fire until
            // the fingers open.
            press = nil
            scroll = ScrollState(active: true) // anchor seeds from the next pointer
        }
```
   In the scroll delta code, invert horizontal with vertical (natural scrolling needs both): `deltaX = config.scrollInvert ? travelX : -travelX`. Update `ScrollAxes`/`scrollInvert` doc comments that say horizontal is never inverted.

i. **Pointer anchor.** In step 5, directly after `if armed, let pointer = pointerPoint(features) {`, replace `let clamped = pointer.clampedToUnit()` with:
```swift
            // Closing a pinch moves the fingertip: hold the cursor while any
            // pinch is forming (and while scrolling), then hand it back
            // without a jump. A press manages its own pinning (tap window).
            let hold = press == nil && (pinchApproaching(features) || scroll.active)
            if hold {
                pointerAnchor.freeze(at: cursor ?? pointer.clampedToUnit())
            } else {
                pointerAnchor.unfreeze(raw: pointer, at: frame.time)
            }
            if press != nil { pointerAnchor.holdOffset(at: frame.time) }
            let clamped = pointerAnchor.point(raw: pointer, at: frame.time).clampedToUnit()
```
   and add, just before the final `} else if cursor.map(` move branch:
```swift
            } else if hold {
                // Pinned: a pinch is forming.
```

- [ ] **Step 5: Run the new tests** — `swift test --filter PinchEngineTests 2>&1 | tail -15`. Expected: all 11 pass. If `testThreeTipScrollFromPointingDoesNotClick` fails with a click, check that `pinchCrowded` uses `releaseRatio` (the wider band) — that is what holds the left button back while the middle finger is still closing.

- [ ] **Step 6: Migrate the old engine tests**

Run `swift test 2>&1 | grep -E "error:|failed" | sed 's/:.*error/ error/' | sort | uniq -c | sort -rn | head -40`. Rules, applied test by test:
- Tests whose subject is **removed behaviour** — finger *dip* clicks (`mouseTap`, `fingerDip`, `mouseTapHalf`), the open-hand trigger (`openRelaxed` arming, `curledTowardCamera` not arming), the index+pinky scroll pose (`scrollPose`, `scrollPoseHalf`), middle click, `dipEngageFactor`/`pinchReleaseRatio` config math: **delete** them. Each one's pinch-scheme replacement is in `PinchEngineTests`.
- Tests of **kept behaviour** that merely used the old pose to arm or click — slot tracking, tracking-loss grace, auto reach, double-click chaining, drag thresholds, dwell click, criss-cross wave, custom/trained gestures, settings decoding: **keep**, swapping `openRelaxed()` → `pointing()` for arming, `mouseTap(indexDown: true)` → `pinching([.index], gap: 0.1)`, `mouseTap(indexDown: false)` → `pointing()`, `fingerDip(.little)` → `pinching([.middle], gap: 0.1)`. Where a kept test asserts `.buttonDown` on the engage frame, assert it after the release frame (deferred press) or after `dragStartDelay`.
- Decoding tests for `pinchEngageRatio` clamps: update expected bounds to `0.20...0.60`.
Expected end state: `swift test` → 0 failures. Record the deleted test names in the commit body.

- [ ] **Step 7: Rename leftovers in the app target** — `swift build 2>&1 | grep error:`; fix each `.openHand` → `.pointer` in `SettingsView.swift`, `GestureGuideView.swift`, `MenuContentView.swift`, `SelfTest.swift`. Copy fixes are Task 9; here only make it compile. Run `swift build` → `Build complete!`.

- [ ] **Step 8: Commit**

```bash
git add -A && git commit -m "feat(core): pinch scheme — index-tip pointer, pinch clicks, deferred press, three-tip scroll"
```

---

### Task 5: Swipes

**Files:**
- Create: `Sources/PawvisCore/Gestures/SwipeDetector.swift`
- Modify: `Sources/PawvisCore/Gestures/GestureEvents.swift`, `GestureConfig.swift`, `GestureEngine.swift`, `Sources/Pawvis/Control/MouseController.swift`
- Test: `Tests/PawvisCoreTests/SwipeDetectorTests.swift`, add to `PinchEngineTests.swift`

**Interfaces:**
- Produces: `public enum SwipeDirection: String, Codable, CaseIterable, Sendable { case left, right, up, down }`; `GestureEvent.swipe(SwipeFingerCount, SwipeDirection)`; `SwipeDetector` (below); `GestureConfig.swipeEnabled/swipeMinDistance/swipeWindow/swipeCooldown`, `GestureConfig.swipeParams`. Direction = direction the **hand moved** on screen.

- [ ] **Step 1: Failing detector tests** — `Tests/PawvisCoreTests/SwipeDetectorTests.swift`:

```swift
import XCTest
@testable import PawvisCore

final class SwipeDetectorTests: XCTestCase {
    private let params = SwipeDetector.Params(minDistance: 0.10, window: 0.30, cooldown: 0.6)

    /// Feeds `frames` frames at 30 fps moving the palm by `step` per frame.
    private func run(_ d: inout SwipeDetector, pose: SwipeFingerCount?, from start: Vec2,
                     step: Vec2, frames: Int, t: inout TimeInterval)
        -> [(SwipeFingerCount, SwipeDirection)] {
        var out: [(SwipeFingerCount, SwipeDirection)] = []
        var p = start
        for _ in 0..<frames {
            t += 1.0 / 30
            if let fired = d.update(pose: pose, palm: p, at: t) { out.append(fired) }
            p = p + step
        }
        return out
    }

    func testFlickLeftFiresOnce() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 3, t: &t)
        let fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(-0.03, 0), frames: 8, t: &t)
        XCTAssertEqual(fired.count, 1)
        XCTAssertEqual(fired.first?.0, .three)
        XCTAssertEqual(fired.first?.1, .left)
    }

    func testUpIsNegativeY() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: .zero, frames: 3, t: &t)
        let fired = run(&d, pose: .four, from: Vec2(0.5, 0.5), step: Vec2(0, -0.03), frames: 8, t: &t)
        XCTAssertEqual(fired.first?.1, .up)
        XCTAssertEqual(fired.first?.0, .four)
    }

    func testSlowDriftNeverFires() {
        var d = SwipeDetector(params: params); var t = 0.0
        let fired = run(&d, pose: .three, from: Vec2(0.2, 0.5), step: Vec2(0.003, 0), frames: 120, t: &t)
        XCTAssertTrue(fired.isEmpty)
    }

    func testDiagonalNeverFires() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 3, t: &t)
        let fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(0.03, 0.03), frames: 8, t: &t)
        XCTAssertTrue(fired.isEmpty)
    }

    func testCooldownThenFiresAgain() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 3, t: &t)
        var fired = run(&d, pose: .three, from: Vec2(0.8, 0.5), step: Vec2(-0.03, 0), frames: 16, t: &t)
        XCTAssertEqual(fired.count, 1, "one swipe per flick inside the cooldown")
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 15, t: &t)
        fired = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: Vec2(0.03, 0), frames: 8, t: &t)
        XCTAssertEqual(fired.first?.1, .right)
    }

    func testNoPoseNoSwipeAndNotEngaged() {
        var d = SwipeDetector(params: params); var t = 0.0
        let fired = run(&d, pose: nil, from: Vec2(0.5, 0.5), step: Vec2(-0.05, 0), frames: 8, t: &t)
        XCTAssertTrue(fired.isEmpty)
        XCTAssertFalse(d.isEngaged)
    }

    func testPoseNeedsTwoFramesToEngage() {
        var d = SwipeDetector(params: params); var t = 0.0
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 1, t: &t)
        XCTAssertFalse(d.isEngaged)
        _ = run(&d, pose: .three, from: Vec2(0.5, 0.5), step: .zero, frames: 1, t: &t)
        XCTAssertTrue(d.isEngaged)
    }
}
```

- [ ] **Step 2: Run to see it fail** — `swift test --filter SwipeDetectorTests 2>&1 | tail -3` → `cannot find 'SwipeDetector'`.

- [ ] **Step 3: Implement** — add to `GestureEvents.swift` (top level, above `GestureEvent`):
```swift
/// Which way the hand moved for a swipe, in screen terms.
public enum SwipeDirection: String, Codable, CaseIterable, Sendable {
    case left, right, up, down
}
```
and inside `GestureEvent`:
```swift
    /// A 3- or 4-finger flick finished (one-shot). The app maps it to the
    /// action assigned to that slot.
    case swipe(SwipeFingerCount, SwipeDirection)
```
Create `Sources/PawvisCore/Gestures/SwipeDetector.swift`:
```swift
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
        samples.append((time, palm))
        samples.removeAll { time - $0.time > params.window }
        guard time >= cooldownUntil, let first = samples.first else { return nil }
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
```

- [ ] **Step 4: Run detector tests** — `swift test --filter SwipeDetectorTests 2>&1 | tail -3` → `Executed 7 tests, with 0 failures`.

- [ ] **Step 5: Config + engine wiring**

`GestureConfig.swift` — add fields, CodingKeys, decoding (with clamps in parentheses):
```swift
    // MARK: Swipes
    /// Hold index+middle+ring (3) or all four fingers (4) up — the cursor
    /// freezes — and flick the hand to swipe like a trackpad.
    public var swipeEnabled: Bool = true
    /// Screen-normalized palm travel inside `swipeWindow` that counts as a flick.
    public var swipeMinDistance: Double = 0.10   // (0.03...0.4)
    public var swipeWindow: TimeInterval = 0.30  // (0.1...1.0)
    /// No second swipe for this long, so the hand's return isn't a swipe back.
    public var swipeCooldown: TimeInterval = 0.6 // (0.1...2.0)

    public var swipeParams: SwipeDetector.Params {
        SwipeDetector.Params(minDistance: swipeMinDistance, window: swipeWindow,
                             cooldown: swipeCooldown)
    }
```
`GestureEngine.swift`:
- State: `private var swipe = SwipeDetector(params: GestureConfig.default.swipeParams)`; in `reset()` add `swipe.reset()`; in the `config` `didSet` add `swipe.params = config.swipeParams` and `if !config.swipeEnabled { swipe.reset() }`.
- In `process`, after `updateScroll(features)` (step 4) add:
```swift
        // 4a. Swipes: a 3/4-finger pose freezes the cursor; a flick fires.
        // Never during a press, a scroll or the two-hand criss-cross wave
        // (whose splayed hands are exactly the 4-finger pose).
        let swipePose: SwipeFingerCount? = (config.swipeEnabled && armed && press == nil
            && !scroll.active && !crissCross.engaged && tracked.count == 1)
            ? features?.swipeFingerCount() : nil
        if let fired = swipe.update(pose: swipePose,
                                    palm: features?.pointerPoint(.palmCenter),
                                    at: frame.time) {
            events.append(.swipe(fired.0, fired.1))
        }
```
- Extend the pointer `hold` (Task 4 i) to `press == nil && (pinchApproaching(features) || scroll.active || swipe.isEngaged)`.
- Add `|| swipe.isEngaged` to all three buttons' `blocked:`.
- `MouseController.apply`: add `.swipe` to the ignored `case .disableTracking, .customGesture, .trainedGesture:` list.

- [ ] **Step 6: Engine tests** — append to `PinchEngineTests`:
```swift
    private func swipes(_ e: [GestureEvent]) -> [String] {
        e.compactMap { if case .swipe(let n, let d) = $0 { return "\(n.rawValue)\(d.rawValue)" } else { return nil } }
    }

    func testThreeFingerFlickSwipesAndFreezesCursor() {
        arm()
        var e = feed(SyntheticHand.swipePose(.three), frames: 3)
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.three, wrist: Vec2(0.5 - Double(i) * 0.03, 0.7)))
        }
        XCTAssertEqual(swipes(e), ["3left"])
        XCTAssertEqual(downs(e), [])
    }

    func testFourFingerFlickUp() {
        arm()
        var e = feed(SyntheticHand.swipePose(.four), frames: 3)
        for i in 1...8 {
            e += feed(SyntheticHand.swipePose(.four, wrist: Vec2(0.5, 0.7 - Double(i) * 0.03)))
        }
        XCTAssertEqual(swipes(e), ["4up"])
    }

    func testCrissCrossWaveDoesNotSwipe() {
        // Two splayed open hands trading sides: the tracking-off wave, never swipes.
        var e: [GestureEvent] = []
        for i in 0..<30 {
            let x = 0.3 + 0.4 * Double(i % 15) / 14
            t += 1.0 / 30
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.openSplayed(wrist: Vec2(x, 0.7), chirality: .right),
                SyntheticHand.openSplayed(wrist: Vec2(1 - x, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertEqual(swipes(e), [])
    }
```
Run `swift test 2>&1 | grep -E "Executed .* tests" | tail -1` → 0 failures.

- [ ] **Step 7: Commit** — `git add -A && git commit -m "feat(core): 3- and 4-finger flick swipes"`

---

### Task 6: Look Up and the app switcher

**Files:**
- Create: `Sources/PawvisCore/Gestures/PinchLatch.swift`, `Sources/PawvisCore/Gestures/AppSwitcherTracker.swift`
- Modify: `GestureEvents.swift`, `GestureConfig.swift`, `GestureEngine.swift`, `MouseController.swift`
- Test: `Tests/PawvisCoreTests/PinchLatchTests.swift`, `AppSwitcherTrackerTests.swift`, add to `PinchEngineTests.swift`

**Interfaces:**
- Produces: `public enum AppSwitcherStep: Equatable, Sendable { case begin, next, previous, commit, cancel }`; `GestureEvent.lookUp`, `GestureEvent.appSwitcher(AppSwitcherStep)`; `OverlayState.isSwitchingApps: Bool`; config `lookUpEnabled`, `appSwitcherEnabled`, `appSwitcherStep`. `forceRelease` emits `.appSwitcher(.cancel)` when a switch is open.

- [ ] **Step 1: Failing tests**

`Tests/PawvisCoreTests/PinchLatchTests.swift`:
```swift
import XCTest
@testable import PawvisCore

final class PinchLatchTests: XCTestCase {
    private func step(_ l: inout PinchLatch, _ r: Double?, blocked: Bool = false) -> PinchLatch.Transition? {
        l.update(ratio: r, engage: 0.35, release: 0.47, debounce: 2, blocked: blocked)
    }

    func testEngagesAfterDebounceAndReleasesWithHysteresis() {
        var l = PinchLatch()
        XCTAssertNil(step(&l, 0.1))
        XCTAssertEqual(step(&l, 0.1), .engaged)
        XCTAssertNil(step(&l, 0.40))      // inside the band: holds
        XCTAssertNil(step(&l, 0.40))
        XCTAssertNil(step(&l, 0.9))
        XCTAssertEqual(step(&l, 0.9), .released)
    }

    func testBlockedPreventsEngageOnly() {
        var l = PinchLatch()
        XCTAssertNil(step(&l, 0.1, blocked: true))
        XCTAssertNil(step(&l, 0.1, blocked: true))
        XCTAssertFalse(l.engaged)
        _ = step(&l, 0.1); _ = step(&l, 0.1)
        XCTAssertTrue(l.engaged)
        _ = step(&l, 0.9, blocked: true)
        XCTAssertEqual(step(&l, 0.9, blocked: true), .released)
    }

    func testMissingRatioHolds() {
        var l = PinchLatch()
        _ = step(&l, 0.1); _ = step(&l, 0.1)
        XCTAssertNil(step(&l, nil))
        XCTAssertTrue(l.engaged)
    }
}
```
`Tests/PawvisCoreTests/AppSwitcherTrackerTests.swift`:
```swift
import XCTest
@testable import PawvisCore

final class AppSwitcherTrackerTests: XCTestCase {
    func testBeginStepsAndCommit() {
        var s = AppSwitcherTracker()
        XCTAssertEqual(s.begin(at: 0.5), .begin)
        XCTAssertEqual(s.move(to: 0.54, step: 0.05), [])
        XCTAssertEqual(s.move(to: 0.61, step: 0.05), [.next, .next])
        XCTAssertEqual(s.move(to: 0.54, step: 0.05), [.previous])
        XCTAssertEqual(s.end(commit: true), .commit)
        XCTAssertFalse(s.active)
    }

    func testCancelAndInactiveEnd() {
        var s = AppSwitcherTracker()
        XCTAssertNil(s.end(commit: true))
        _ = s.begin(at: 0.5)
        XCTAssertEqual(s.end(commit: false), .cancel)
        XCTAssertEqual(s.move(to: 0.9, step: 0.05), [])
    }
}
```
Run: `swift test --filter "PinchLatchTests|AppSwitcherTrackerTests" 2>&1 | tail -3` → compile errors.

- [ ] **Step 2: Implement**

`Sources/PawvisCore/Gestures/PinchLatch.swift`:
```swift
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
```
Add to `GestureEvents.swift` (top level): 
```swift
/// The ⌘Tab switcher, driven by a held thumb–pinky pinch.
public enum AppSwitcherStep: Equatable, Sendable {
    /// ⌘ goes down and Tab is pressed: the switcher opens on the next app.
    case begin
    /// Tab / ⇧Tab while ⌘ stays down.
    case next, previous
    /// ⌘ comes up: the selected app activates.
    case commit
    /// Escape, then ⌘ up: the switcher closes without switching.
    case cancel
}
```
inside `GestureEvent`:
```swift
    /// Thumb–ring pinch (one-shot): look up the item under the cursor.
    case lookUp
    /// The app switcher's lifecycle; see `AppSwitcherStep`.
    case appSwitcher(AppSwitcherStep)
```
and in `OverlayState`: `public var isSwitchingApps: Bool = false` (doc: "True while the ⌘Tab switcher is held open.").
`Sources/PawvisCore/Gestures/AppSwitcherTracker.swift`:
```swift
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
```
Run: `swift test --filter "PinchLatchTests|AppSwitcherTrackerTests" 2>&1 | tail -3` → 5 tests pass.

- [ ] **Step 3: Config + engine wiring**

`GestureConfig.swift` (with CodingKeys + decoding):
```swift
    // MARK: Look Up and app switcher
    /// Thumb–ring pinch looks up the item under the cursor (⌃⌘D).
    public var lookUpEnabled: Bool = true
    /// Hold a thumb–pinky pinch for the ⌘Tab switcher; move the hand
    /// sideways to pick an app; open the pinch to switch.
    public var appSwitcherEnabled: Bool = true
    /// Screen-normalized sideways travel per app in the switcher.
    public var appSwitcherStep: Double = 0.05 // (0.01...0.3)
```
`GestureEngine.swift`:
- State: `private var lookUpLatch = PinchLatch()`, `private var switcherLatch = PinchLatch()`, `private var appSwitcher = AppSwitcherTracker()`.
- `forceRelease`: after the button-up block add
```swift
        // The switcher holds ⌘ down: it must always come back up.
        if let step = appSwitcher.end(commit: false) { events.append(.appSwitcher(step)) }
        lookUpLatch.reset()
        switcherLatch.reset()
```
- `updateTrigger` `pressing` adds `|| appSwitcher.active`.
- Pointer `hold` adds `|| appSwitcher.active`; all three buttons' `blocked:` add `|| appSwitcher.active || lookUpLatch.engaged`.
- In `process`, after step 6 (buttons), add:
```swift
        // 6¼. Thumb–ring → Look Up; thumb–pinky → app switcher. Only from a
        // hand doing nothing else, with index and middle clear of the thumb.
        let indexClear = (features?.pinchRatio(to: .index) ?? 0) > config.releaseRatio
        let middleClear = (features?.pinchRatio(to: .middle) ?? 0) > config.releaseRatio
        let pinchBusy = !armed || press != nil || scroll.active || swipe.isEngaged
            || crissCross.engaged || !indexClear || !middleClear
        if config.lookUpEnabled,
           lookUpLatch.update(ratio: features?.pinchRatio(to: .ring),
                              engage: config.engageRatio, release: config.releaseRatio,
                              debounce: config.pinchDebounceFrames,
                              blocked: pinchBusy || switcherLatch.engaged) == .engaged {
            events.append(.lookUp)
        }
        if config.appSwitcherEnabled {
            switch switcherLatch.update(ratio: features?.pinchRatio(to: .little),
                                        engage: config.engageRatio, release: config.releaseRatio,
                                        debounce: config.pinchDebounceFrames,
                                        blocked: pinchBusy || lookUpLatch.engaged) {
            case .engaged?:
                events.append(.appSwitcher(appSwitcher.begin(at: pointerPoint(features)?.x ?? 0.5)))
            case .released?:
                if let step = appSwitcher.end(commit: true) { events.append(.appSwitcher(step)) }
            case nil:
                if let x = pointerPoint(features)?.x {
                    events += appSwitcher.move(to: x, step: config.appSwitcherStep)
                        .map { .appSwitcher($0) }
                }
            }
        }
```
- Overlay: in step 8 set `overlay.isSwitchingApps = appSwitcher.active`.
- `handleNoHands`: the grace-expiry branch already calls `forceRelease`, which now cancels the switcher.
- `MouseController.apply`: add `.lookUp, .appSwitcher` to the ignored cases.

- [ ] **Step 4: Engine tests** — append to `PinchEngineTests`:
```swift
    private func switcher(_ e: [GestureEvent]) -> [AppSwitcherStep] {
        e.compactMap { if case .appSwitcher(let s) = $0 { return s } else { return nil } }
    }

    func testRingPinchLooksUpOnce() {
        arm()
        let e = feed(SyntheticHand.pinching([.ring], gap: 0.1), frames: 10)
        XCTAssertEqual(e.filter { $0 == .lookUp }.count, 1)
        XCTAssertEqual(downs(e), [])
    }

    func testPinkyPinchSwitchesApps() {
        arm()
        var e = feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 3)
        for i in 1...6 {
            e += feed(SyntheticHand.pinching([.little], gap: 0.1,
                                             wrist: Vec2(0.5 + Double(i) * 0.02, 0.7)))
        }
        e += feed(SyntheticHand.pointing(wrist: Vec2(0.62, 0.7)), frames: 4)
        let steps = switcher(e)
        XCTAssertEqual(steps.first, .begin)
        XCTAssertTrue(steps.contains(.next))
        XCTAssertEqual(steps.last, .commit)
        XCTAssertEqual(downs(e), [])
    }

    func testForceReleaseCancelsAppSwitcher() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 3)
        XCTAssertEqual(switcher(engine.forceRelease(at: t)), [.cancel])
    }

    func testHandLossCancelsAppSwitcher() {
        arm()
        feed(SyntheticHand.pinching([.little], gap: 0.1), frames: 3)
        let e = feed(nil, frames: 15) // past the 0.30 s grace
        XCTAssertEqual(switcher(e), [.cancel])
    }
```
Run `swift test 2>&1 | grep -E "Executed .* tests" | tail -1` → 0 failures.

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat(core): thumb–ring Look Up and thumb–pinky app switcher"`

---

### Task 7: Two-hand zoom

**Files:**
- Create: `Sources/PawvisCore/Gestures/TwoHandZoom.swift`
- Modify: `GestureEvents.swift`, `GestureConfig.swift`, `GestureEngine.swift`, `MouseController.swift`
- Test: `Tests/PawvisCoreTests/TwoHandZoomTests.swift`, add to `PinchEngineTests.swift`

**Interfaces:**
- Produces: `public enum ZoomDirection: Equatable, Sendable { case zoomIn, zoomOut }`; `GestureEvent.zoom(ZoomDirection)`; config `zoomEnabled`, `zoomStep`.

- [ ] **Step 1: Failing tests** — `Tests/PawvisCoreTests/TwoHandZoomTests.swift`:
```swift
import XCTest
@testable import PawvisCore

final class TwoHandZoomTests: XCTestCase {
    func testSpreadZoomsInCloseZoomsOut() {
        var z = TwoHandZoom()
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.4, 0.5), Vec2(0.6, 0.5)), step: 0.06), [])
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.33, 0.5), Vec2(0.67, 0.5)), step: 0.06), [.zoomIn, .zoomIn])
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.37, 0.5), Vec2(0.63, 0.5)), step: 0.06), [.zoomOut])
    }

    func testEndingResetsAnchor() {
        var z = TwoHandZoom()
        _ = z.update(pinchPoints: (Vec2(0.4, 0.5), Vec2(0.6, 0.5)), step: 0.06)
        XCTAssertEqual(z.update(pinchPoints: nil, step: 0.06), [])
        XCTAssertFalse(z.active)
        XCTAssertEqual(z.update(pinchPoints: (Vec2(0.1, 0.5), Vec2(0.9, 0.5)), step: 0.06), [])
    }
}
```
Run → compile error.

- [ ] **Step 2: Implement** — `GestureEvents.swift`: top-level `public enum ZoomDirection: Equatable, Sendable { case zoomIn, zoomOut }` and inside `GestureEvent`: `/// Two-hand pinch spread (in) or closed (out) by one step. case zoom(ZoomDirection)`. Create `Sources/PawvisCore/Gestures/TwoHandZoom.swift`:
```swift
import Foundation

/// Both hands pinching thumb to index: spreading them apart zooms in one
/// step per `step` of extra distance, bringing them together zooms out.
public struct TwoHandZoom: Equatable, Sendable {
    public private(set) var active = false
    private var anchorDistance: Double = 0

    public init() {}

    /// `pinchPoints`: both hands' pinch points while both pinch, else nil.
    public mutating func update(pinchPoints: (Vec2, Vec2)?, step: Double) -> [ZoomDirection] {
        guard let points = pinchPoints, step > 0 else {
            active = false
            return []
        }
        let distance = points.0.distance(to: points.1)
        guard active else {
            active = true
            anchorDistance = distance
            return []
        }
        var out: [ZoomDirection] = []
        while distance - anchorDistance >= step {
            anchorDistance += step
            out.append(.zoomIn)
        }
        while anchorDistance - distance >= step {
            anchorDistance -= step
            out.append(.zoomOut)
        }
        return out
    }

    public mutating func reset() {
        active = false
    }
}
```

- [ ] **Step 3: Config + engine wiring**

Config (CodingKeys + decoding):
```swift
    // MARK: Zoom
    /// Pinch thumb to index on both hands, then spread or close them.
    public var zoomEnabled: Bool = true
    /// Screen-normalized change in hand distance per zoom step.
    public var zoomStep: Double = 0.06 // (0.01...0.3)
```
Engine: state `private var zoom = TwoHandZoom()`, `zoom.reset()` in `reset()`. Add:
```swift
    private func zoomPinchPoints(_ tracked: [TrackedHand]) -> (Vec2, Vec2)? {
        guard config.zoomEnabled, armed, tracked.count == 2, press == nil else { return nil }
        let limit = zoom.active ? config.releaseRatio : config.engageRatio
        let points = tracked.compactMap { th -> Vec2? in
            guard let f = looseFeatures(of: th.hand),
                  f.fingersPinched(below: limit).contains(.index) else { return nil }
            return f.pinchPoint(with: .index)
        }
        return points.count == 2 ? (points[0], points[1]) : nil
    }

    /// The other hand is pinching too: the primary's pinch is half of a zoom,
    /// not a click.
    private func otherHandPinching(_ tracked: [TrackedHand], primary: Int) -> Bool {
        tracked.contains { th in
            th.slotID != primary
                && (looseFeatures(of: th.hand)?.fingersPinched(below: config.releaseRatio)
                    .contains(.index) ?? false)
        }
    }
```
In `process` after step 4a (swipes):
```swift
        // 4b. Two-hand zoom.
        events += zoom.update(pinchPoints: zoomPinchPoints(tracked), step: config.zoomStep)
            .map { .zoom($0) }
```
Add `|| zoom.active || otherHandPinching(tracked, primary: primary.slotID)` to the left and right buttons' `blocked:`, and `|| zoom.active` to the pointer `hold`. `MouseController.apply`: add `.zoom` to the ignored cases.

- [ ] **Step 4: Engine test** — append to `PinchEngineTests`:
```swift
    func testTwoHandPinchSpreadZooms() {
        arm()
        var e: [GestureEvent] = []
        for i in 0..<12 {
            t += 1.0 / 30
            let spread = 0.15 + Double(i) * 0.02
            e += engine.process(HandFrame(time: t, hands: [
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 + spread, 0.7), chirality: .right),
                SyntheticHand.pinching([.index], gap: 0.1, wrist: Vec2(0.5 - spread, 0.7), chirality: .left),
            ])).events
        }
        XCTAssertTrue(e.contains(.zoom(.zoomIn)))
        XCTAssertEqual(downs(e), [])
    }
```
Run full suite → 0 failures. If the primary engages a click before the second hand appears in the same frame batch, the test is wrong (both hands are present from frame 1) — investigate `otherHandPinching`, don't loosen the assertion.

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat(core): two-hand pinch zoom"`

---

### Task 8: App layer — dispatch, swipe settings, ⌘Tab, natural scroll, eval output

**Files:**
- Create: `Sources/PawvisCore/Config/SwipeSettings.swift`, `Sources/Pawvis/Control/AppSwitcherController.swift`
- Modify: `Sources/PawvisCore/Config/PawvisSettings.swift`, `Sources/Pawvis/App/PawvisController.swift`, `Sources/Pawvis/Control/GestureActionRunner.swift`, `Sources/Pawvis/App/GestureEval.swift`
- Test: `Tests/PawvisCoreTests/SwipeSettingsTests.swift`

**Interfaces:**
- Consumes: events from Tasks 5–7.
- Produces: `SwipeSettings.action(fingers:direction:) -> GestureAction?`, `PawvisSettings.swipes`.

- [ ] **Step 1: Failing settings tests** — `Tests/PawvisCoreTests/SwipeSettingsTests.swift`:
```swift
import XCTest
@testable import PawvisCore

final class SwipeSettingsTests: XCTestCase {
    func testDefaultsMatchTrackpad() {
        let s = SwipeSettings()
        XCTAssertEqual(s.action(fingers: .three, direction: .right)?.kind, .browserBack)
        XCTAssertEqual(s.action(fingers: .three, direction: .left)?.kind, .browserForward)
        XCTAssertEqual(s.action(fingers: .three, direction: .up)?.kind, .missionControl)
        XCTAssertEqual(s.action(fingers: .three, direction: .down)?.kind, .appWindows)
        XCTAssertEqual(s.action(fingers: .four, direction: .left)?.kind, .desktopRight)
        XCTAssertEqual(s.action(fingers: .four, direction: .right)?.kind, .desktopLeft)
        XCTAssertEqual(s.action(fingers: .four, direction: .up)?.kind, .missionControl)
        XCTAssertEqual(s.action(fingers: .four, direction: .down)?.kind, .showDesktop)
    }

    func testRoundTripAndUnassign() throws {
        var s = SwipeSettings()
        s.setAction(nil, fingers: .three, direction: .up)
        s.setAction(GestureAction(kind: .playPause), fingers: .four, direction: .down)
        let back = try JSONDecoder().decode(SwipeSettings.self, from: JSONEncoder().encode(s))
        XCTAssertNil(back.action(fingers: .three, direction: .up))
        XCTAssertEqual(back.action(fingers: .four, direction: .down)?.kind, .playPause)
    }

    func testMissingSettingsDecodeToDefaults() throws {
        let s = try JSONDecoder().decode(PawvisSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(s.swipes, SwipeSettings())
    }
}
```
Run → compile error.

- [ ] **Step 2: Implement `SwipeSettings`** — `Sources/PawvisCore/Config/SwipeSettings.swift`:
```swift
import Foundation

/// What each swipe slot (3 or 4 fingers × direction) does. Defaults follow
/// the Mac trackpad: the hand moving left goes "forward"/to the desktop on
/// the right, as fingers on a trackpad do.
public struct SwipeSettings: Codable, Equatable, Sendable {
    /// Keyed "3-left", "4-up", …; an explicit `nil` entry means unassigned.
    private var slots: [String: GestureAction?]

    public init() {
        slots = [:]
        for fingers in SwipeFingerCount.allCases {
            for direction in SwipeDirection.allCases {
                slots[Self.key(fingers, direction)] = Self.defaultAction(fingers, direction)
            }
        }
    }

    public func action(fingers: SwipeFingerCount, direction: SwipeDirection) -> GestureAction? {
        let key = Self.key(fingers, direction)
        guard let stored = slots[key] else { return Self.defaultAction(fingers, direction) }
        return stored
    }

    public mutating func setAction(_ action: GestureAction?, fingers: SwipeFingerCount,
                                   direction: SwipeDirection) {
        slots[Self.key(fingers, direction)] = .some(action)
    }

    private static func key(_ f: SwipeFingerCount, _ d: SwipeDirection) -> String {
        "\(f.rawValue)-\(d.rawValue)"
    }

    private static func defaultAction(_ f: SwipeFingerCount, _ d: SwipeDirection) -> GestureAction {
        switch (f, d) {
        case (.three, .left): return GestureAction(kind: .browserForward)
        case (.three, .right): return GestureAction(kind: .browserBack)
        case (.four, .left): return GestureAction(kind: .desktopRight)
        case (.four, .right): return GestureAction(kind: .desktopLeft)
        case (_, .up): return GestureAction(kind: .missionControl)
        case (.three, .down): return GestureAction(kind: .appWindows)
        case (.four, .down): return GestureAction(kind: .showDesktop)
        }
    }

    enum CodingKeys: String, CodingKey { case slots }

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let stored = try? c.decodeIfPresent([String: GestureAction?].self, forKey: .slots) {
            for (key, value) in stored where slots.keys.contains(key) { slots[key] = value }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(slots, forKey: .slots)
    }
}
```
In `PawvisSettings.swift` add `public var swipes: SwipeSettings = SwipeSettings()` next to `customGestures`, add `swipes` to its CodingKeys, and decode it in its tolerant `init(from:)` exactly the way `customGestures` is decoded (`if let v = try? c.decodeIfPresent(SwipeSettings.self, forKey: .swipes) { swipes = v }`). Run `swift test --filter SwipeSettingsTests` → 3 pass.

- [ ] **Step 3: ⌘-holding controller** — `Sources/Pawvis/Control/AppSwitcherController.swift`:
```swift
import CoreGraphics
import Foundation
import PawvisCore

/// Holds ⌘ down across frames for the pinch-driven ⌘Tab switcher. The one
/// place a modifier stays down between events, so every exit path must reach
/// `commit` or `cancel` (the engine's `forceRelease` guarantees one).
final class AppSwitcherController {
    private let source = CGEventSource(stateID: .hidSystemState)
    private var commandDown = false

    private enum Key {
        static let command: CGKeyCode = 55
        static let shift: CGKeyCode = 56
        static let tab: CGKeyCode = 48
        static let escape: CGKeyCode = 53
    }

    func apply(_ step: AppSwitcherStep) {
        switch step {
        case .begin:
            if !commandDown {
                post(Key.command, down: true, flags: .maskCommand)
                commandDown = true
            }
            tap(Key.tab, flags: .maskCommand)
        case .next:
            guard commandDown else { return }
            tap(Key.tab, flags: .maskCommand)
        case .previous:
            guard commandDown else { return }
            post(Key.shift, down: true, flags: [.maskCommand, .maskShift])
            tap(Key.tab, flags: [.maskCommand, .maskShift])
            post(Key.shift, down: false, flags: .maskCommand)
        case .commit:
            releaseCommand()
        case .cancel:
            if commandDown { tap(Key.escape, flags: .maskCommand) }
            releaseCommand()
        }
    }

    /// Safety net for app quit: never leave ⌘ logically down.
    func releaseCommand() {
        guard commandDown else { return }
        post(Key.command, down: false, flags: [])
        commandDown = false
    }

    private func tap(_ key: CGKeyCode, flags: CGEventFlags) {
        post(key, down: true, flags: flags)
        post(key, down: false, flags: flags)
    }

    /// Paced like TextTyper: back-to-back key posts are intermittently
    /// dropped, and a lost ⌘-up would wedge the keyboard.
    private func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
        usleep(8000)
    }
}
```

- [ ] **Step 4: Chord passthrough** — in `GestureActionRunner` add:
```swift
    /// A bare key chord (Look Up, zoom steps), through the same typist.
    func press(_ chord: KeyChord) {
        typer.press(chord)
    }
```

- [ ] **Step 5: One dispatcher in `PawvisController`**

Add properties: `private let appSwitcher = AppSwitcherController()`.
Add:
```swift
    /// Every engine event goes through here — frame output and forceRelease
    /// output alike — so non-mouse events (the app switcher's ⌘ above all)
    /// are never dropped on the floor by `MouseController`.
    private func deliver(_ events: [GestureEvent], at time: TimeInterval) {
        for event in events {
            switch event {
            case .swipe(let fingers, let direction):
                guard let action = settingsStore.settings.swipes.action(
                    fingers: fingers, direction: direction) else { continue }
                let feedback = actionRunner.perform(action)
                gestureNotice = (text: "🐾 \(feedback)", until: time + Self.gestureNoticeSeconds)
            case .lookUp:
                actionRunner.press(KeyChord(key: "d", modifiers: [.control, .command]))
            case .zoom(let direction):
                actionRunner.press(KeyChord(key: direction == .zoomIn ? "=" : "-",
                                            modifiers: [.command]))
            case .appSwitcher(let step):
                appSwitcher.apply(step)
            default:
                break
            }
        }
        mouse.apply(events)
    }
```
Replace the two `mouse.apply(engine.forceRelease(at: CACurrentMediaTime()))` call sites (≈lines 427, 466) with `deliver(engine.forceRelease(at: CACurrentMediaTime()), at: CACurrentMediaTime())`; replace `mouse.apply(events.filter { $0 != .disableTracking })` with `deliver(events.filter { $0 != .disableTracking }, at: time)` and the final `mouse.apply(events)` in the frame handler with `deliver(events, at: time)`. In the app-termination path (search `applicationWillTerminate` in `PawvisApp.swift` / controller shutdown), call `appSwitcher.releaseCommand()` via a new `controller.releaseHeldKeys()` method that does exactly that. Add `overlayState.isSwitchingApps` to the `interacting` expression.

- [ ] **Step 6: Natural scrolling** — at `engine.config = settings.gestures` (≈line 1002) use:
```swift
        var gestures = settings.gestures
        // Synthetic scroll events don't get the system's natural-scrolling
        // flip, so apply it here: with natural scrolling on (the macOS
        // default), moving the hand up scrolls the content up, like a trackpad.
        let natural = UserDefaults.standard
            .persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.swipescrolldirection"] as? Bool ?? true
        if natural { gestures.scrollInvert.toggle() }
        engine.config = gestures
```

- [ ] **Step 7: Eval output** — in `GestureEval.swift`'s event switch add:
```swift
            case .swipe(let n, let d):
                print(String(format: "  %6.2fs  SWIPE %d %@", time, n.rawValue, d.rawValue))
            case .lookUp:
                print(String(format: "  %6.2fs  LOOKUP", time))
            case .appSwitcher(let step):
                print(String(format: "  %6.2fs  SWITCHER %@", time, "\(step)"))
            case .zoom(let z):
                print(String(format: "  %6.2fs  ZOOM %@", time, "\(z)"))
            case .buttonUp(let b, _, let n):
                if verbose { print(String(format: "  %6.2fs  (buttonUp %@ ×%d)", time, b.rawValue, n)) }
            case .scroll(let dx, let dy):
                if verbose { print(String(format: "  %6.2fs  (scroll %.3f %.3f)", time, dx, dy)) }
```
and in the verbose per-frame line append pinch ratios:
```swift
            let ratios = Finger.allCases.map { f in
                features.pinchRatio(to: f).map { String(format: "%@=%.2f", f.rawValue, $0) } ?? "\(f.rawValue)=–"
            }.joined(separator: " ")
            print("           pinch \(ratios) swipe=\(features.swipeFingerCount().map { "\($0.rawValue)" } ?? "–")")
```

- [ ] **Step 8: Verify** — `swift build && swift test 2>&1 | grep -E "Executed .* tests" | tail -1` → 0 failures. `make app` succeeds. Then the machine check of the actions this layer relies on:
```bash
"build/Camera Controls.app/Contents/MacOS/Pawvis" --action-eval missionControl
"build/Camera Controls.app/Contents/MacOS/Pawvis" --action-eval desktopRight
```
Expected: Mission Control opens / desktop moves (needs Accessibility granted to the new app).

- [ ] **Step 9: Commit** — `git add -A && git commit -m "feat(app): swipe actions, ⌘Tab switcher, Look Up, zoom, natural scrolling"`

---

### Task 9: Settings, guide and onboarding copy

**Files:**
- Modify: `Sources/Pawvis/UI/SettingsView.swift`, `Sources/Pawvis/UI/GestureGuideView.swift`, `Sources/Pawvis/UI/WelcomeView.swift`

**Interfaces:**
- Consumes: `GestureActionPicker(action: Binding<GestureAction?>)` (existing, `CustomGesturesView.swift:218`), `SwipeSettings.action/setAction`.

- [ ] **Step 1: Mouse tab** — in `MouseSettingsTab`:
  - Delete the `Button("Practice the moves") { PracticeWindow.show() }` (both occurrences in the file) and the practice sentence in the caption below it.
  - Click section: title `"Click — pinch"`, caption `"Pinch your thumb and index fingertip to click; hold the pinch and move to drag. The cursor rides your index fingertip and holds still while a pinch closes."`. Sensitivity slider: `range: 0.20...0.60`, caption `"Right = a looser pinch clicks. Left = the fingertips must touch."`.
  - Replace the right-click finger picker row with caption-only `SettingToggle(title: "Right-click", caption: "Pinch thumb and middle fingertip.", isOn: $store.settings.gestures.rightClickEnabled)` and delete the finger `Picker` row.
  - Delete the two middle-click rows.
  - Scroll toggle caption: `"Pinch thumb, index and middle fingertips together and move your hand to scroll — up/down and sideways."`; invert caption: `"Follows your Mac's natural-scrolling setting; this flips it."`.
  - Pointer-source row caption: `"The index fingertip is the default for the pinch controls."`.
- [ ] **Step 2: Swipes section** — add after the scroll rows:
```swift
            Divider()

            SettingToggle(
                title: "Swipes",
                caption: "Hold index, middle and ring up (3 fingers) or all four (4 fingers) — the cursor freezes — and flick your hand.",
                isOn: $store.settings.gestures.swipeEnabled)

            ForEach(SwipeFingerCount.allCases, id: \.self) { fingers in
                ForEach(SwipeDirection.allCases, id: \.self) { direction in
                    SettingRow(title: "\(fingers.rawValue) fingers, hand moves \(direction.rawValue)") {
                        GestureActionPicker(action: Binding(
                            get: { store.settings.swipes.action(fingers: fingers, direction: direction) },
                            set: { store.settings.swipes.setAction($0, fingers: fingers, direction: direction) }))
                    }
                    .disabled(!store.settings.gestures.swipeEnabled)
                }
            }

            SettingToggle(title: "Look Up (thumb–ring pinch)", isOn: $store.settings.gestures.lookUpEnabled)
            SettingToggle(title: "App switcher (thumb–pinky pinch, move sideways, let go)",
                          isOn: $store.settings.gestures.appSwitcherEnabled)
            SettingToggle(title: "Zoom (pinch with both hands, spread or close)",
                          isOn: $store.settings.gestures.zoomEnabled)
```
If `SettingRow` requires a `caption:` argument, pass `caption: ""`. If `GestureActionPicker` is `private`/`fileprivate`, make it `internal`.
- [ ] **Step 3: Tracking tab** — the trigger picker's caption for `.pointer`: `"Raise your index finger to take the cursor; make a fist for a moment to let go."` (the `switch` at ≈line 393).
- [ ] **Step 4: Gesture Guide** — in `GestureGuideView.pointingRows`, replace the body with:
```swift
    private var pointingRows: [Row] {
        [
            Row(symbol: "hand.point.up.left.fill", title: "Point",
                detail: "Raise your index finger. The cursor follows its tip. Make a fist to let go."),
            Row(symbol: "hand.pinch.fill", title: "Click and drag",
                detail: "Pinch thumb and index. Quick = click, twice = double-click, hold and move = drag."),
            Row(symbol: "hand.pinch", title: "Right-click",
                detail: "Pinch thumb and middle finger."),
            Row(symbol: "arrow.up.and.down.and.arrow.left.and.right", title: "Scroll",
                detail: "Pinch thumb, index and middle together, then move your hand — any direction."),
            Row(symbol: "hand.raised.fingers.spread.fill", title: "Swipes",
                detail: "3 fingers (index, middle, ring) or all 4 up, then flick. Defaults: up = Mission Control; 3 left/right = forward/back; 4 left/right = next/previous desktop. Change them in Settings → Mouse."),
            Row(symbol: "rectangle.stack", title: "Switch apps",
                detail: "Pinch thumb and pinky to open ⌘Tab, move sideways to pick, let go to switch."),
            Row(symbol: "text.magnifyingglass", title: "Look Up",
                detail: "Pinch thumb and ring finger over a word."),
            Row(symbol: "plus.magnifyingglass", title: "Zoom",
                detail: "Pinch thumb and index on both hands, then spread apart or bring together."),
        ]
    }
```
Delete helpers/properties that become unused (the compiler lists them as warnings; remove only those flagged `never used`).
- [ ] **Step 5: Welcome** — in `WelcomeView.swift` delete the block that opens `PracticeWindow` after the tour (≈lines 244–253) and the sentence `"Next comes a two-minute practice round… skip it any time. "` from the text at ≈line 262.
- [ ] **Step 6: Verify** — `swift build` clean, `swift test` 0 failures, `make app`, then look at the screens:
```bash
PAWVIS_NO_AUTOSTART=1 PAWVIS_OPEN_SETTINGS=1 open "build/Camera Controls.app"
PAWVIS_NO_AUTOSTART=1 PAWVIS_OPEN_GUIDE=1 open "build/Camera Controls.app"
```
(env vars only reach the app if launched via the binary: use `PAWVIS_NO_AUTOSTART=1 PAWVIS_OPEN_GUIDE=1 "build/Camera Controls.app/Contents/MacOS/Pawvis" &`). Screenshot both with `screencapture -x /tmp/cc-settings.png` and check the Mouse tab and guide text.
- [ ] **Step 7: Commit** — `git add -A && git commit -m "feat(ui): pinch-scheme settings, swipe slots, gesture guide"`

---

### Task 10: Tune on real hands and sign off

**Files:**
- Modify (only if tuning requires): default values in `Sources/PawvisCore/Gestures/GestureConfig.swift`
- Create: `docs/tuning/2026-10-08-clips.md` (results table)

This task needs the user in front of the camera.

- [ ] **Step 1: Record clips** (user, with QuickTime → New Movie Recording, built-in camera, ~10 s each, saved to `~/Movies/cc-clips/`): `point.mov` (move around, no clicks), `click.mov` (5 clicks), `drag.mov`, `right.mov` (5 right-clicks), `scroll.mov` (scroll up/down/left/right), `swipe3.mov` and `swipe4.mov` (2 flicks each direction), `switcher.mov`, `lookup.mov`, `idle.mov` (talking with hands, typing, resting — must fire nothing).
- [ ] **Step 2: Evaluate**
```bash
for f in ~/Movies/cc-clips/*.mov; do "build/Camera Controls.app/Contents/MacOS/Pawvis" --gesture-eval "$f"; done | tee /tmp/cc-eval.txt
```
Expected per clip: the intended events with the right counts, and **zero** events in `idle.mov`. Use `--verbose` to read pinch ratios at the moments that misfire; adjust only the defaults in `GestureConfig` (`pinchEngageRatio`, `pinchReleaseHysteresis`, `pinchApproachMargin`, `swipeMinDistance`, `swipeCooldown`, `appSwitcherStep`), re-run all clips after each change, and if a default changes update the matching assertion in `PinchEngineTests.testDefaults` only if it asserts that value. Record before/after in `docs/tuning/2026-10-08-clips.md`.
- [ ] **Step 3: Manual checklist in the built app** (grant Camera + Accessibility to Camera Controls first): point and click a Finder item; double-click to open; drag a file; right-click menu; scroll a long web page both axes; 3-finger flick back/forward in Safari; 4-finger flick between desktops; flick up for Mission Control; ⌘Tab to another app and back; Look Up a word; zoom in/out in a browser; fist releases control; switch tracking off from the menu bar mid-⌘Tab and confirm ⌘ isn't stuck (type a letter in a text field — it must type, not trigger a shortcut).
- [ ] **Step 4: Resource check** — with the app tracking for 30 s: `ps -o %cpu=,rss= -p $(pgrep -f "Camera Controls.app")` sampled 5×; expect within ±20% of Pawvis's measured ~45% of one core / ~150 MB.
- [ ] **Step 5: Commit** — `git add -A && git commit -m "chore: tune pinch thresholds on recorded clips"`

## Self-review notes

- Spec coverage: fork/identity/updater (T1); pinch & pose reads (T2); click stability (T3, T4i); pointer/clicks/drag/scroll incl. two-axis & natural (T4, T8 Step 6); swipes + defaults + per-slot config (T5, T8, T9); app switcher incl. ⌘ safety (T6, T8); Look Up (T6, T8); zoom incl. click suppression (T7); settings (T9); guide rewrite, practice disabled (T9); custom gestures untouched and still blocked during pinches via existing `pressOrScrollActive` context; testing strategy (all tasks + T10).
- Deviation from spec wording: the spec named a new `PinchGestureEngine` class. The plan instead replaces the open-hand logic inside the existing `GestureEngine` and adds small pure units — same behaviour, keeps the existing slot tracking, grace periods and auto-reach that would otherwise be duplicated.
- Spec update: zoom no longer "cancels a click in progress" (a posted mouse-down can't be un-sent); instead a primary pinch can't engage a click while the other hand is pinching, and zoom can't start during a press.
