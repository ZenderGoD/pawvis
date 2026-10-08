import AVFoundation
import Foundation
import PawvisCore

/// `Pawvis --gesture-eval <video…> [--verbose]` — run the real hand-tracking
/// and gesture pipeline over recorded video and print every custom gesture
/// that fires. The ground-truth harness for the motion gestures: synthetic
/// unit tests can't tell you what Vision does to a real hand mid-swipe
/// (it blurs, drops frames, loses joints), but a webcam recording of the
/// actual gesture can. Record a clip of the gesture, then ask the machine.
///
/// Every custom gesture is enabled at default sensitivity; the engine runs
/// its live default configuration (mirroring included, so directions come
/// out as the user would experience them for an unmirrored recording).
func runGestureEval(_ args: [String]) -> Int32 {
    let verbose = args.contains("--verbose")
    let paths = args.filter { !$0.hasPrefix("--") }
    guard !paths.isEmpty else {
        print("usage: Pawvis --gesture-eval <video-file…> [--verbose]")
        return 2
    }

    var failures = 0
    for path in paths {
        print("=== \(path)")
        if !evalVideo(at: URL(fileURLWithPath: path), verbose: verbose) {
            failures += 1
        }
    }
    return failures == 0 ? 0 : 1
}

private func evalVideo(at url: URL, verbose: Bool) -> Bool {
    let asset = AVURLAsset(url: url)
    guard let reader = try? AVAssetReader(asset: asset) else {
        print("  can't read"); return false
    }
    // Synchronous loading is fine here: this is a CLI tool, not the app path.
    guard let track = asset.tracks(withMediaType: .video).first else {
        print("  no video track"); return false
    }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    reader.add(output)
    reader.startReading()

    let tracking = HandTrackingService()
    var evalConfig = GestureConfig.default
    // Threshold sweeps: CC_ENGAGE overrides the click pinch threshold.
    if let raw = ProcessInfo.processInfo.environment["CC_ENGAGE"], let v = Double(raw) {
        evalConfig.pinchEngageRatio = v
    }
    let engine = GestureEngine(config: evalConfig)
    var custom = CustomGestureDetector.Config()
    custom.enabled = Set(CustomGesture.allCases)
    engine.customConfig = custom

    var frames = 0
    var handFrames = 0
    var fired: [(TimeInterval, CustomGesture)] = []
    var presses = 0

    while let buffer = output.copyNextSampleBuffer() {
        let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        let hands = tracking.detectHands(in: buffer)
        frames += 1
        if !hands.isEmpty { handFrames += 1 }

        let (events, overlay) = engine.process(HandFrame(time: time, hands: hands))
        for event in events {
            switch event {
            case .customGesture(let gesture):
                fired.append((time, gesture))
                print(String(format: "  %6.2fs  FIRED %@", time, gesture.rawValue))
            case .buttonDown:
                presses += 1
                if verbose { print(String(format: "  %6.2fs  (buttonDown)", time)) }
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
            default:
                break
            }
        }

        if verbose, let hand = hands.first,
           let features = HandFeatures(hand: hand, thresholds: PoseThresholds(),
                                       minJointConfidence: 0.25) {
            let openness = features.openness().map { String(format: "%.2f", $0) } ?? "–"
            let spread = features.fingertipGatherSpread().map { String(format: "%.2f", $0) } ?? "–"
            let point = features.gatherPoint()
                .map { String(format: "(%.2f,%.2f)", $0.x, $0.y) } ?? "–"
            print(String(format: "  %6.2fs  hands=%d open=%@ spread=%@ bunch=%@ thumb=%@",
                         time, hands.count, openness, spread, point,
                         features.thumbDirection()?.rawValue ?? "–"))
            let ratios = Finger.allCases.map { f in
                features.pinchRatio(to: f).map { String(format: "%@=%.2f", f.rawValue, $0) } ?? "\(f.rawValue)=–"
            }.joined(separator: " ")
            print("           pinch \(ratios) swipe=\(features.swipeFingerCount().map { "\($0.rawValue)" } ?? "–")")
            let reach = Finger.allCases.map { f -> String in
                guard let w = hand[.wrist], let m = hand[f.mcp], let t = hand[f.tip],
                      let pip = features.pipAngle(of: f) else { return "\(f.rawValue)=–" }
                return String(format: "%@=%.2f/%.2f", f.rawValue, w.distance(to: t) / max(w.distance(to: m), 1e-6), pip)
            }.joined(separator: " ")
            print("           reach/pip \(reach)")
            if let palm = features.pointerPoint(.palmCenter) {
                print(String(format: "           palm (%.4f,%.4f)", palm.x, palm.y))
            }
            let curled = Finger.allCases.filter { features.isCurled($0) == true }.map(\.rawValue)
            let extended = Finger.allCases.filter { features.isExtended($0) == true }.map(\.rawValue)
            let cursor = overlay.cursor.map { String(format: "(%.3f,%.3f)", $0.x, $0.y) } ?? "–"
            print("           pointer=\(features.isPointerPose()) orient=\(features.wiggleOrientation().map { "\($0)" } ?? "–") ext=\(extended) curled=\(curled)")
            print("           armed=\(overlay.armed) cursor=\(cursor) grab=\(overlay.grabbed) right=\(overlay.rightGrabbed) scroll=\(overlay.isScrolling) switch=\(overlay.isSwitchingApps) events=\(events.count)")
        }
    }

    print("  frames \(frames), with hands \(handFrames), presses \(presses)")
    if fired.isEmpty {
        print("  no custom gestures fired")
    } else {
        let summary = fired.map(\.1.rawValue).joined(separator: ", ")
        print("  fired: \(summary)")
    }
    return true
}
