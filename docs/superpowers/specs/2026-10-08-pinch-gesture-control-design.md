# Pinch Gesture Control — Design

Date: 2026-10-08
Status: Draft, awaiting review

## Goal

Control a Mac (cursor, clicks, scroll, trackpad gestures, app switching, common
shortcuts) with one hand in front of the webcam, using mainly the thumb, index
and middle fingers instead of a full open hand. Built as a fork of
[Pawvis](https://github.com/alexandriax/pawvis) (MIT, Swift, Apple Vision),
which was tried on 2026-10-08 and judged a good base: low resource use
(~45% of one core, ~150 MB on an M4 Pro) and solid infrastructure.

## Decisions already made

| Topic | Decision |
|---|---|
| Base | Fork Pawvis rather than build from scratch |
| Old control scheme | **Replaced** — the open-hand scheme is removed, not kept as an option |
| Pointing vs. swiping | **By pose** — index-only/pinch = pointing; 3 or 4 fingers up freezes the cursor for swipes |
| Other Pawvis features | Kept: voice control, theremin, custom gestures, practice/guide (guide updated) |
| Future (out of scope) | Replace the voice backend with Whisper |

## Gesture map

"Pinch X" means the thumb tip touching finger X's tip.

| Gesture | Action |
|---|---|
| Index finger up (others relaxed) | Cursor follows the **index fingertip** |
| Pinch index (quick) | Left click; two quick pinches = double click |
| Pinch index (hold + move) | Left drag |
| Pinch middle | Right click (hold + move = right drag) |
| Pinch index + middle together (all three tips) and move | Scroll, vertical and horizontal, smooth pixel scrolling |
| Pinch ring | Look Up (⌃⌘D) |
| Pinch pinky | App switcher (⌘Tab) — see below |
| Index + middle + ring up, flick | 3-finger swipe (cursor frozen) |
| All four fingers up, flick | 4-finger swipe (cursor frozen) |
| Both hands pinching index, spread / close | Zoom in / out (⌘= / ⌘−) |
| Fist, or hand out of view | Park: cursor stops, nothing fires |

### Default swipe actions (configurable per direction in Settings)

| | 3 fingers | 4 fingers |
|---|---|---|
| Left / Right | Browser back / forward | Previous / next desktop |
| Up | Mission Control | Mission Control |
| Down | App Exposé | Show Desktop |

Each slot can be set to any existing Pawvis action (window placement, media,
volume, brightness, tabs, open app, keyboard shortcut, shell command).

### App switcher (pinky pinch)

- Pinch → ⌘ goes down and Tab is pressed: the switcher appears on the next app.
- While held, moving the hand right/left by one step (~0.6 hand-widths)
  sends Tab / ⇧Tab to move through apps.
- Release → ⌘ goes up, the selected app activates.
- A quick pinch-and-release therefore jumps to the previous app, as ⌘Tab does.
- Safety: ⌘ is always released when the hand is lost, parks, or tracking stops.

## Architecture

### Fork setup

- Pawvis history imported into this repo (`camera-controls`); upstream kept as
  the `upstream` git remote for cherry-picking fixes.
- New identity so it never collides with installed Pawvis: app name
  **Camera Controls**, bundle ID `com.cameracontrols.CameraControls`
  (both easy to change). Separate camera/accessibility permissions.
- Self-updater disabled (it would replace the fork with upstream Pawvis).
  The update section in Settings is removed.

### Changes (hand-control layer only)

1. **`HandFeatures` (PawvisCore/Hands)** — new reads, each normalized by hand
   scale so distance from the camera doesn't matter:
   - `pinchDistance(to finger)` — thumb tip to fingertip.
   - `pinchState` — which fingers are pinched, with hysteresis (enter and exit
     thresholds differ) so a borderline pinch doesn't flicker.
   - `isPointerPose` (index extended), `isThreeFingerPose`, `isFourFingerPose`.
2. **New `PinchGestureEngine` (PawvisCore/Gestures)** replacing the open-hand
   state machine inside `GestureEngine`. It emits the same `GestureEvent`s
   (move, button down/up, scroll) the rest of the app already consumes, plus
   new events for swipes, app switcher and zoom. States:
   - **Parked** — no hand, fist, or not yet armed. Arming = pointer pose held
     ~150 ms (stops typing/resting hands from grabbing the cursor).
   - **Pointer** — cursor follows the smoothed index tip; pinches produce
     clicks, drags, scroll, Look Up, app switcher.
   - **Swipe** — entered when 3 or 4 fingers are up; cursor frozen; a flick
     (palm travels > threshold within ~300 ms) fires one swipe, then a short
     cooldown. Lowering back to index-only returns to Pointer.
3. **Click stability** — pinching moves the index tip, which would drag the
   cursor off target. At pinch onset the cursor freezes; it only moves again
   once the hand travels past a small dead zone (that also distinguishes click
   from drag). A quick release inside the dead zone is always a clean click.
4. **Scroll** — while the three-tip pinch is held, hand movement maps to
   pixel scroll deltas on both axes, following the system's natural-scrolling
   setting.
5. **Actions** — swipes reuse `GestureActionRunner` and `SpaceSwitcher`
   (which already posts real Dock swipe events, so desktop switching animates
   like a trackpad). The app switcher needs a small new controller that holds
   ⌘ across frames.
6. **Settings** — the "Tracking: open hand / any hand / custom only" choice
   is replaced by the pinch scheme; new settings for swipe slot actions and
   pinch sensitivity. Custom-gesture settings unchanged.
7. **Gesture Guide** — rewritten for the new map. Practice lessons are
   disabled until they are rewritten (later phase).

### Unchanged

Camera pipeline, Vision hand tracking, One Euro smoothing, idle throttling,
attention gate (look-to-control), custom gestures, voice control, theremin,
overlays, menu bar kill switch.

## Error handling and safety

- Hand lost / parked / tracking stopped / app quit → release every mouse
  button and the held ⌘ key (existing `releaseAllButtons` extended).
- Conflicts resolve by priority: three-tip scroll pinch > single-finger
  pinches; Swipe pose > Pointer. A pinch that changes fingers mid-hold ends
  the current action before starting the next.
- Only the primary (first-armed) hand controls the cursor. While the other
  hand is pinching its index, the primary's pinch can't start a click (it's
  half of a zoom), and zoom can't start while a click/drag is in progress.
- A pinch press is held back until it is clearly a click, a drag or a
  long-press (≤0.3 s), so a pinch that grows into the three-tip scroll pinch
  never clicks.
- Custom gestures still fire, but never while a pinch or swipe is in progress.

## Testing

- **Unit tests** (`swift test`) using Pawvis's `SyntheticHands` helpers:
  pinch detection and hysteresis, pose reads, every state transition, click
  vs. drag, scroll direction, swipe direction and cooldown, ⌘ always released.
- **Recorded-video evaluation** (`--gesture-eval`): record short clips of each
  gesture and of "normal hand use" (talking, typing, resting); tune thresholds
  until the gestures fire and the normal clips fire nothing.
- **`--action-eval`** to confirm each action works on this Mac.
- **Manual checklist** in the built app before calling it done.

## Phases

1. Fork setup: import, rename, disable updater, build and tests green.
2. `HandFeatures` pinch and pose reads, with tests.
3. `PinchGestureEngine`: pointer, clicks, drag, scroll — replacing open-hand.
4. Swipes, app switcher, Look Up, zoom; settings for swipe slots.
5. Gesture Guide rewrite; disable stale practice lessons; threshold tuning
   with recorded clips.

Later: practice lessons for the new gestures; Whisper voice backend.

## Open risks

- Vision's thumb tracking under pinches near the camera edge may be noisy;
  thresholds must come from real recordings, not guesses.
- Pinky-pinch and ring-pinch are less natural for some hands; if they misfire
  in testing they become settings-assignable rather than defaults.
