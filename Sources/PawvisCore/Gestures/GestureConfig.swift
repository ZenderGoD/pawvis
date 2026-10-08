import Foundation

/// What a tracked hand must do before it controls the cursor. Tracking itself
/// always runs while enabled — this gates only whether the hand may move the
/// cursor and click.
public enum ControlTrigger: String, Codable, CaseIterable, Sendable {
    /// Show an open hand to take control; curl three or more fingers (a
    /// fist, or just pointing) for a moment to let go — upstream's open-hand
    /// trigger. Keeps a hand that is merely visible (resting, typing) from
    /// dragging the cursor around. Default. (Raw value kept from interim
    /// builds.)
    case pointer
    /// Any tracked hand controls the cursor immediately (the original
    /// behavior).
    case anyHand
    /// The cursor is never taken: no pointing, no clicks, no scrolling.
    /// Hands are still tracked and the custom gestures (and the tracking-off
    /// wave) still fire — the hands-as-a-remote mode.
    case gesturesOnly

    public var displayName: String {
        switch self {
        case .pointer: return "Open hand"
        case .anyHand: return "Any detected hand"
        case .gesturesOnly: return "Never — custom gestures only"
        }
    }
}

/// How the hand drives the cursor.
public enum PointerMode: String, Codable, CaseIterable, Sendable {
    /// Like a trackpad: control starts wherever the cursor already is, and
    /// hand movement moves it from there.
    case relative
    /// Each spot in front of the camera maps to a spot on screen, as upstream
    /// Pawvis does. Default.
    case absolute
}

/// Which directions the scroll pose scrolls in. Vertical-only is the
/// default — most content scrolls one way, and a hand hovering in the air
/// always drifts a little sideways.
public enum ScrollAxes: String, Codable, CaseIterable, Sendable {
    /// Vertical hand travel scrolls; sideways travel is ignored.
    case vertical
    /// Both: sideways hand travel emits horizontal (axis-2) wheel deltas
    /// alongside the vertical ones, each axis with its own deadband.
    case both
}

/// How the interaction box — the slice of the camera view that maps onto the
/// whole screen — is chosen.
public enum ReachMode: String, Codable, CaseIterable, Sendable {
    /// Sized from the hand actually being tracked: a big (close) hand gets a
    /// wide box, a small (far) hand a tight one, so the sweep needed to cross
    /// the screen feels the same at any distance from the camera. Default.
    case auto
    /// `interactionBox` verbatim — the Reach slider, and nothing else.
    case manual
}

/// Tunables for the (deliberately minimal) gesture engine: the palm moves the
/// cursor, dipping the index finger clicks/drags, a second finger's dip
/// right-clicks, and the scroll pose scrolls. Thresholds, smoothing, and
/// slot-tracking defaults come from sporecaster's tuned values.
public struct GestureConfig: Codable, Equatable, Sendable {
    // MARK: Control trigger
    /// What arms cursor control: `.pointer` requires showing an open hand
    /// before the cursor follows; `.anyHand` follows any tracked hand.
    public var controlTrigger: ControlTrigger = .pointer

    // MARK: Click detection
    /// Thumb-tip to fingertip distance, in hand scales, below which a pinch
    /// engages (the Sensitivity slider; the key predates the pinch scheme).
    /// Higher = a looser pinch clicks. Light on purpose: fingertips need only
    /// come close (a hard pinch reads ≈0.05). The thumb resting on a curled
    /// finger (≈0.22–0.30) is excluded separately — that finger is folded
    /// deep into the palm (see `HandFeatures.activePinchRatio`).
    ///
    /// Picked by sweeping a recorded session: 0.20 caught every click and
    /// right-click and scrolled reliably; looser values made an index pinch
    /// also read as a middle pinch (the middle tip rests ≈0.37–0.42 from the
    /// thumb during it).
    public var pinchEngageRatio: Double = 0.20
    /// How much past the engage threshold the ratio must recover to release:
    /// enough band to stop boundary chatter while the tips hover apart.
    public var pinchReleaseHysteresis: Double = 0.08
    /// What the engine compares the thumb–index pinch ratio against.
    public var engageRatio: Double { pinchEngageRatio }
    /// Release tracks engage by the hysteresis.
    public var releaseRatio: Double { engageRatio + pinchReleaseHysteresis }
    // MARK: Dip click (upstream Pawvis)
    /// The click is upstream's finger dip: hand open, dip the index finger
    /// (left) or the pinky (right) like tapping a mouse button. The tap
    /// differential idles near 1.0 and drops to ≈0.5 on a dip. This is the
    /// Sensitivity slider (upstream's 0.45 default and 0.30…0.60 range).
    public var dipSensitivity: Double = 0.45
    public static let dipEngageFactor = 1.5
    public var dipEngageRatio: Double { dipSensitivity * Self.dipEngageFactor }
    public var dipReleaseRatio: Double { dipEngageRatio + 0.08 }

    /// Ring and pinky (Look Up, app switcher) need a true pinch: those
    /// fingers rest close to the thumb (measured ≈0.2–0.4) in a relaxed hand.
    public var strictEngageRatio: Double = 0.12
    public var strictReleaseRatio: Double { strictEngageRatio + 0.06 }
    /// Consecutive frames past a threshold before the transition fires, in
    /// *both* directions. sporecaster needed none on MediaPipe; Vision's
    /// landmarks spike often enough that single-frame noise must not click.
    public var pinchDebounceFrames: Int = 2

    // MARK: Right click
    /// Dip a second finger to press the right button. The open index-tap hand
    /// leaves a lone finger's drop unambiguous.
    public var rightClickEnabled: Bool = true
    /// Whose dip right-clicks. The little finger is the one the click doesn't
    /// use, and dropping it barely disturbs the rest of the hand — but it
    /// can never be the finger already pressing the left button, so setting
    /// this to `.index` simply turns right-click off.
    public var rightClickFinger: Finger = .little
    /// The right-click dip rides the same sensitivity slider and dip factor
    /// as the left button.
    public var rightEngageRatio: Double { dipEngageRatio }
    /// Release tracks engage by the same hysteresis as the left button.
    public var rightReleaseRatio: Double { dipReleaseRatio }

    // MARK: Middle click
    /// Dip a third finger to press the middle button. Off by default — two
    /// buttons cover most hands, and a third dip costs a finger the scroll
    /// pose and right-click might want.
    public var middleClickEnabled: Bool = false
    /// Whose dip middle-clicks. Same rules as `rightClickFinger`: `.index`
    /// (the left button's finger) turns it off, and so does colliding with
    /// the active right-click finger — right-click keeps the finger.
    public var middleClickFinger: Finger = .ring
    /// The middle-click dip rides the same sensitivity slider and dip factor
    /// as the other two buttons.
    public var middleEngageRatio: Double { engageRatio }
    /// Release tracks engage by the same hysteresis as the other buttons.
    public var middleReleaseRatio: Double { releaseRatio }

    // MARK: Scroll
    /// Fold the middle and ring fingers in — index and little stay up — and
    /// vertical hand movement scrolls instead of moving the cursor (which
    /// parks while the pose is held).
    public var scrollEnabled: Bool = true
    /// Flip which way the page moves relative to the hand. Off: hand up =
    /// scroll up (`.scroll` deltas are positive-up wheel units). Vertical
    /// only, like a mouse's scroll-direction setting — horizontal is never
    /// inverted.
    public var scrollInvert: Bool = false
    /// Whether sideways hand travel scrolls too. Vertical-only by default.
    public var scrollAxes: ScrollAxes = .both
    /// Screen-heights (or -widths) of content scrolled per screen-height
    /// (or -width) of hand travel — the Scroll speed slider. The engine
    /// emits normalized deltas; the app's posting layer applies this gain.
    /// >1 because a page-per-sweep felt sluggish next to a trackpad.
    public var scrollGain: Double = 2.2
    /// The Scroll speed slider's range; the tolerant decoder clamps stored
    /// values into it, so a hand-edited settings file can't post glacial or
    /// screen-length wheel steps.
    public static let scrollGainRange: ClosedRange<Double> = 0.5...5.0

    // MARK: Pinch approach
    /// The cursor freezes while any (uncurled) fingertip is within
    /// `releaseRatio + pinchApproachMargin` of the thumb, so closing a pinch
    /// can't drag the cursor off its target. See `PointerAnchor`.
    /// Wide on purpose: after a pinch opens, the fingertip keeps springing
    /// back (to ≈1.3 when pointing) well past the release threshold; the hold
    /// lasts until it has mostly returned.
    /// Zone = release + margin ≈ 0.53: wide enough for the second scroll
    /// finger hovering on its way in (measured 0.17–0.46), well under a
    /// relaxed index (≥0.8).
    public var pinchApproachMargin: Double = 0.25
    /// The approach hold gives up after this long without a pinch closing, so
    /// a thumb merely resting near a finger can't park the cursor for good.
    public var pinchApproachMaxHold: TimeInterval = 0.40
    /// After a pinch releases, the fingertip keeps springing back for a few
    /// frames; the cursor holds this long so it doesn't drift off the click
    /// (and so a double-click's second pinch lands where the first did).
    /// 0 (off) with the palm pointer and dip click, as upstream: neither a
    /// dip nor a pinch moves the palm, so there is no spring-back to hide.
    public var releaseSettle: TimeInterval = 0
    /// No click may begin this soon after control is taken: the fingers are
    /// still unfolding as the hand opens (stray clicks measured there).
    public var armSettle: TimeInterval = 0.3

    /// How long a pinch press waits before its mouse-down is posted, unless
    /// it is released (a click) or dragged first. The window in which a pinch
    /// can still grow into the three-tip scroll pinch without clicking.
    ///
    /// Measured: a real three-tip scroll pinch often closes one finger 0.3–1 s
    /// before the other, so the window is generous; quick clicks never feel
    /// it (they announce on release) and drags start as soon as they move.
    ///
    /// 0 with the dip click: upstream posts the down the moment the finger
    /// dips (a dip doesn't grow into the scroll pinch the way a pinch did).
    public var pressAnnounceDelay: TimeInterval = 0

    // MARK: Swipes
    /// Hold index+middle+ring (3) or all four fingers (4) up — the cursor
    /// freezes — and flick the hand to swipe like a trackpad.
    public var swipeEnabled: Bool = true
    /// Screen-normalized palm travel inside `swipeWindow` that counts as a flick.
    /// An open hand also moves the cursor, so a flick must be a short, fast
    /// burst — more than an ordinary move to a target.
    public var swipeMinDistance: Double = 0.15
    public var swipeWindow: TimeInterval = 0.25
    /// No second swipe for this long, so the hand's return isn't a swipe back.
    public var swipeCooldown: TimeInterval = 0.6

    public var swipeParams: SwipeDetector.Params {
        SwipeDetector.Params(minDistance: swipeMinDistance, window: swipeWindow,
                             cooldown: swipeCooldown)
    }

    // MARK: Look Up and app switcher
    /// Thumb–ring pinch looks up the item under the cursor (⌃⌘D).
    public var lookUpEnabled: Bool = true
    /// Hold a thumb–pinky pinch for the ⌘Tab switcher; move the hand
    /// sideways to pick an app; open the pinch to switch.
    public var appSwitcherEnabled: Bool = true
    /// Screen-normalized sideways travel per app in the switcher.
    public var appSwitcherStep: Double = 0.05

    // MARK: Zoom
    /// Pinch thumb to index on both hands, then spread or close them.
    public var zoomEnabled: Bool = true
    /// Screen-normalized change in hand distance per zoom step.
    public var zoomStep: Double = 0.06

    // MARK: Dwell click
    /// Click by holding still: with cursor control armed and no button down,
    /// keeping the cursor inside a small radius for `dwellSeconds` emits one
    /// left click at the settled spot. The cursor must then leave that radius
    /// before another dwell can begin — re-arm by movement, so resting in
    /// place clicks exactly once, never a stream. The accessibility path for
    /// hands that can't manage a crisp index dip; off by default.
    public var dwellClickEnabled: Bool = false
    /// How long the cursor must hold still before the dwell click fires.
    public var dwellSeconds: TimeInterval = 1.0

    // MARK: Tracking-off wave
    /// Hold up both hands open with fingers spread wide (a double high-five)
    /// and cross them over each other back and forth to switch hand tracking
    /// off entirely — the same full stop as the menu bar toggle. Optional,
    /// on by default.
    public var crissCrossDisableEnabled: Bool = true
    /// How many times the hands must trade sides before tracking switches
    /// off. Two is one full wave: cross over, then back.
    public var crissCrossDisableCrossings: Int = 2

    // MARK: Click timing
    /// Two clicks within this interval (and within `doubleClickSlop`) become a
    /// double-click (macOS default ballpark).
    public var doubleClickInterval: TimeInterval = 0.45
    /// Max cursor travel (screen-normalized) between clicks that still chains
    /// into a double-click.
    public var doubleClickSlop: Double = 0.025
    /// Cursor travel (screen-normalized) beyond which a pinch starts dragging.
    /// Below this the cursor holds still, so quick clicks don't micro-drag.
    public var dragActivationDistance: Double = 0.010
    /// Tap window: for this long after the button goes down, nothing drags and
    /// the cursor stays pinned at the press point. Movement alone was starting
    /// drags, which turned nearly every quick click into a micro-drag — a hand
    /// in the air always drifts a little while the fingers close and open.
    public var dragStartDelay: TimeInterval = 0.30
    /// Travel inside the tap window that means the drag is deliberate (a flick,
    /// not press wobble), starting the drag immediately.
    public var dragIntentDistance: Double = 0.030
    /// Minimum travel between emitted drag positions. Overlapping fingertips
    /// confuse Vision, so a held pinch shivers by a fraction of a percent;
    /// re-emitting that shiver reads as a shaking drag. Plain moves use half
    /// this, enough to kill stationary shimmer without feeling sticky.
    public var jitterDeadband: Double = 0.004

    // MARK: Pointer
    /// The landmark the cursor rides. The palm is the default because it is
    /// the one part of the hand no click gesture moves (see AGENTS.md); the
    /// fingertip sources are more direct but wobble whenever a finger dips,
    /// so they suit control styles whose clicks move no fingers — dwell
    /// clicking above all.
    public var pointerSource: PointerSource = .palmCenter
    /// Hand-position mapping (absolute, as upstream Pawvis — default) or
    /// trackpad-style (relative, opt-in).
    public var pointerMode: PointerMode = .absolute
    /// sporecaster's landmark tuning, applied to every joint. Vision is noisier
    /// than MediaPipe, so this is the floor for smoothing, not the ceiling.
    public var smoothing: OneEuroFilter.Params = .landmark

    // MARK: Pose classification thresholds (used by hand features)
    public var poseThresholds: PoseThresholds = PoseThresholds()

    // MARK: Tracking robustness
    public var minHandConfidence: Double = 0.30
    public var minJointConfidence: Double = 0.25
    /// If tracking drops out mid-pinch, keep state alive this long before
    /// releasing the button (sporecaster resets slots at 300 ms).
    public var trackingLossGrace: TimeInterval = 0.30

    // MARK: Mapping
    /// The manual box, and the starting point the automatic one drifts from.
    public var interactionBox: InteractionBox = .default
    /// Whether the engine sizes the box to the hand it can see (`.auto`) or
    /// uses `interactionBox` verbatim (`.manual`).
    public var reachMode: ReachMode = .auto
    public var mirrorCamera: Bool = true

    public init() {}

    public static let `default` = GestureConfig()

    /// Bump whenever a tuning default below changes: saved settings carry
    /// every value, so existing installs only pick up retuned defaults
    /// through `adoptCurrentTuning()` (run once per version by the app).
    public static let tuningVersion = 3

    /// Replace the engine tuning — thresholds, timings, smoothing — with the
    /// current defaults, keeping the user's own choices: switches, the
    /// sensitivity-style preferences (scroll speed, click-vs-grab), pointer
    /// mode and source, and the trigger.
    public mutating func adoptCurrentTuning() {
        let fresh = GestureConfig.default
        pinchEngageRatio = fresh.pinchEngageRatio
        pinchReleaseHysteresis = fresh.pinchReleaseHysteresis
        strictEngageRatio = fresh.strictEngageRatio
        pinchDebounceFrames = fresh.pinchDebounceFrames
        pinchApproachMargin = fresh.pinchApproachMargin
        pinchApproachMaxHold = fresh.pinchApproachMaxHold
        releaseSettle = fresh.releaseSettle
        pressAnnounceDelay = fresh.pressAnnounceDelay
        swipeMinDistance = fresh.swipeMinDistance
        swipeWindow = fresh.swipeWindow
        swipeCooldown = fresh.swipeCooldown
        appSwitcherStep = fresh.appSwitcherStep
        zoomStep = fresh.zoomStep
        smoothing = fresh.smoothing
        poseThresholds = fresh.poseThresholds
    }

    enum CodingKeys: String, CodingKey {
        case controlTrigger
        case pinchEngageRatio, pinchReleaseHysteresis, pinchDebounceFrames
        case pinchApproachMargin, pressAnnounceDelay, pinchApproachMaxHold, releaseSettle
        case dipSensitivity
        case swipeEnabled, swipeMinDistance, swipeWindow, swipeCooldown
        case lookUpEnabled, appSwitcherEnabled, appSwitcherStep
        case zoomEnabled, zoomStep
        case rightClickEnabled, rightClickFinger
        case middleClickEnabled, middleClickFinger
        case scrollEnabled, scrollInvert, scrollAxes, scrollGain
        case dwellClickEnabled, dwellSeconds
        case crissCrossDisableEnabled, crissCrossDisableCrossings
        case doubleClickInterval, doubleClickSlop, dragActivationDistance
        case dragStartDelay, dragIntentDistance, jitterDeadband
        case pointerSource, pointerMode, smoothing, poseThresholds
        case minHandConfidence, minJointConfidence, trackingLossGrace
        case interactionBox, reachMode, mirrorCamera
    }

    /// Field-tolerant decoding: unknown/missing/mistyped fields (including
    /// keys from retired gestures) keep defaults instead of failing the tree.
    ///
    /// Every *numeric* field is additionally clamped to a sane range after
    /// decoding — a well-typed value still isn't validated by `Codable`, and
    /// an out-of-range one can wedge the engine rather than merely fail to
    /// apply (measured: `pinchEngageRatio: 5.0` clicks an idle hand
    /// immediately and makes the release threshold physically unreachable,
    /// so the button never comes back up). Ranges come from the matching
    /// settings-UI slider where `SettingsView` has one; where it doesn't,
    /// from the field's own doc comment above. See `Comparable.clamped(to:)`.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let v = try? c.decodeIfPresent(ControlTrigger.self, forKey: .controlTrigger) { controlTrigger = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .pinchEngageRatio) {
            // Settings → Mouse → "Sensitivity" slider (`range: 0.30...0.60`).
            // This is the reproduced bug: unclamped, 5.0 makes engageRatio
            // (×1.5) exceed any real hand's idle ratio, so every hand reads
            // as already-clicked, and releaseRatio becomes unreachable.
            pinchEngageRatio = v.clamped(to: 0.06...0.50)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .pinchReleaseHysteresis) {
            // No slider. `pinchReleaseRatio` = engage + this, and it must
            // stay reachable by a real hand (idle ratio ~1.0) even at the
            // engage slider's max (0.90) — the same "unreachable release"
            // hazard as pinchEngageRatio, one field over. 0 is a legal
            // (if chattery) floor; 0.2 keeps the worst case at 1.10.
            pinchReleaseHysteresis = v.clamped(to: 0...0.3)
        }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .pinchDebounceFrames) {
            // No slider (fixed at 2). Must stay ≥ 1: "0 or negative disables
            // all debounce" is this field's own version of the same hazard.
            // Capped at 10 (~0.33 s at 30 fps) so a runaway value can't
            // silently disable clicking, scrolling and the criss-cross wave
            // in the other direction (frame counts that can never accrue).
            pinchDebounceFrames = v.clamped(to: 1...10)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .pinchApproachMargin) {
            pinchApproachMargin = v.clamped(to: 0...0.8)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .dipSensitivity) {
            dipSensitivity = v.clamped(to: 0.30...0.60)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .releaseSettle) {
            releaseSettle = v.clamped(to: 0...0.6)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .pinchApproachMaxHold) {
            pinchApproachMaxHold = v.clamped(to: 0.1...2.0)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .pressAnnounceDelay) {
            pressAnnounceDelay = v.clamped(to: 0...1.0)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .swipeEnabled) { swipeEnabled = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .swipeMinDistance) {
            swipeMinDistance = v.clamped(to: 0.03...0.4)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .swipeWindow) {
            swipeWindow = v.clamped(to: 0.1...1.0)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .swipeCooldown) {
            swipeCooldown = v.clamped(to: 0.1...2.0)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .lookUpEnabled) { lookUpEnabled = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .appSwitcherEnabled) { appSwitcherEnabled = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .appSwitcherStep) {
            appSwitcherStep = v.clamped(to: 0.01...0.3)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .zoomEnabled) { zoomEnabled = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .zoomStep) {
            zoomStep = v.clamped(to: 0.01...0.3)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .rightClickEnabled) { rightClickEnabled = v }
        if let v = try? c.decodeIfPresent(Finger.self, forKey: .rightClickFinger) { rightClickFinger = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .middleClickEnabled) { middleClickEnabled = v }
        if let v = try? c.decodeIfPresent(Finger.self, forKey: .middleClickFinger) { middleClickFinger = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .scrollEnabled) { scrollEnabled = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .scrollInvert) { scrollInvert = v }
        if let v = try? c.decodeIfPresent(ScrollAxes.self, forKey: .scrollAxes) { scrollAxes = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .scrollGain) {
            // Clamped to the slider's range, not trusted verbatim: the gain
            // multiplies straight into posted wheel pixels.
            scrollGain = min(max(v, Self.scrollGainRange.lowerBound), Self.scrollGainRange.upperBound)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .dwellClickEnabled) { dwellClickEnabled = v }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .dwellSeconds) {
            // Settings → Mouse → "Dwell time" slider (`range: 0.5...3.0`).
            // A negative or zero dwell would fire the instant the cursor
            // settles — the wedge class the sibling clamps exist for.
            dwellSeconds = v.clamped(to: 0.5...3.0)
        }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .crissCrossDisableEnabled) { crissCrossDisableEnabled = v }
        // The pointer source is an enum: an unknown raw value already fails
        // decode and keeps the palm default, so there is no range to clamp.
        if let v = try? c.decodeIfPresent(PointerSource.self, forKey: .pointerSource) { pointerSource = v }
        if let v = try? c.decodeIfPresent(PointerMode.self, forKey: .pointerMode) { pointerMode = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .crissCrossDisableCrossings) {
            // Settings → Tracking → "Crossings required" stepper (`in: 1...6`).
            crissCrossDisableCrossings = v.clamped(to: 1...6)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .doubleClickInterval) {
            // No slider. "macOS default ballpark" per the doc comment above;
            // 0.1...1.5 s is a generous margin around that ballpark without
            // letting the window collapse to zero or run away indefinitely.
            doubleClickInterval = v.clamped(to: 0.1...1.5)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .doubleClickSlop) {
            // No slider. Screen-normalized travel; 0.2 (a fifth of the
            // screen) is already far past any useful slop over the 0.025
            // default, and 0 is a legal (strict) floor.
            doubleClickSlop = v.clamped(to: 0...0.2)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .dragActivationDistance) {
            // No slider. Screen-normalized travel; same reasoning as
            // doubleClickSlop, generous headroom over the 0.010 default.
            dragActivationDistance = v.clamped(to: 0...0.1)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .dragStartDelay) {
            // Settings → Mouse → "Click vs. grab" slider (`range: 0...0.6`).
            dragStartDelay = v.clamped(to: 0...0.6)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .dragIntentDistance) {
            // No slider. Screen-normalized travel, generous headroom over
            // the 0.030 default (kept above dragActivationDistance's own
            // ceiling, matching the "further than activation" semantics).
            dragIntentDistance = v.clamped(to: 0...0.15)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .jitterDeadband) {
            // No slider. The reproduced bug's sibling hazard: "negative
            // jitterDeadband floods move events." 0.05 keeps the ceiling
            // well short of making the cursor feel stuck (default 0.004).
            jitterDeadband = v.clamped(to: 0...0.05)
        }
        if let v = try? c.decodeIfPresent(OneEuroFilter.Params.self, forKey: .smoothing) { smoothing = v }
        if let v = try? c.decodeIfPresent(PoseThresholds.self, forKey: .poseThresholds) { poseThresholds = v }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .minHandConfidence) {
            // No slider. A Vision confidence score, physically bounded to
            // [0, 1] — `frame.hands.filter { $0.confidence >= … }` drops
            // every hand forever if this decodes above 1.0.
            minHandConfidence = v.clamped(to: 0...1)
        }
        if let v = try? c.decodeIfPresent(Double.self, forKey: .minJointConfidence) {
            // No slider. Same [0, 1] confidence semantics as minHandConfidence.
            minJointConfidence = v.clamped(to: 0...1)
        }
        if let v = try? c.decodeIfPresent(TimeInterval.self, forKey: .trackingLossGrace) {
            // No slider. The reproduced bug's other sibling: "negative
            // trackingLossGrace releases held buttons on every one-frame
            // dropout." Capped at 5 s so a runaway value can't leave a
            // button held long after the hand — and the user — are gone.
            trackingLossGrace = v.clamped(to: 0...5)
        }
        if let v = try? c.decodeIfPresent(InteractionBox.self, forKey: .interactionBox) { interactionBox = v }
        if let v = try? c.decodeIfPresent(ReachMode.self, forKey: .reachMode) { reachMode = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .mirrorCamera) { mirrorCamera = v }
    }
}
