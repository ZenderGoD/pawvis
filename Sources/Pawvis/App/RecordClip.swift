import AVFoundation
import Foundation

/// `Pawvis --record-clip <seconds> <out.mov>` — records the built-in camera
/// to a movie file for `--gesture-eval`, with the app's own camera
/// permission. Launch it with `open -n -W -a … --args --record-clip …` so
/// macOS judges the camera request as the app's, not the terminal's (a
/// terminal host without a camera usage description is refused silently).
/// Progress goes to `<out.mov>.log`, since `open` detaches stdout.
func runRecordClip(_ args: [String]) -> Int32 {
    guard args.count >= 2, let seconds = Double(args[0]), seconds > 0 else {
        print("usage: Pawvis --record-clip <seconds> <out.mov>")
        return 2
    }
    let outURL = URL(fileURLWithPath: args[1])
    let logURL = URL(fileURLWithPath: args[1] + ".log")
    func log(_ line: String) {
        let stamped = String(format: "%.3f %@\n", Date().timeIntervalSince1970, line)
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(Data(stamped.utf8))
            try? handle.close()
        } else {
            try? Data(stamped.utf8).write(to: logURL)
        }
    }
    try? FileManager.default.removeItem(at: outURL)
    try? FileManager.default.removeItem(at: logURL)

    var authorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    if !authorized {
        let done = DispatchSemaphore(value: 0)
        AVCaptureDevice.requestAccess(for: .video) { granted in
            authorized = granted
            done.signal()
        }
        done.wait()
    }
    guard authorized else {
        log("camera access denied")
        return 1
    }
    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video),
          let input = try? AVCaptureDeviceInput(device: device) else {
        log("no camera")
        return 1
    }

    let session = AVCaptureSession()
    session.sessionPreset = .hd1280x720
    let output = AVCaptureMovieFileOutput()
    output.maxRecordedDuration = CMTime(seconds: seconds, preferredTimescale: 600)
    guard session.canAddInput(input), session.canAddOutput(output) else {
        log("cannot configure session")
        return 1
    }
    session.addInput(input)
    session.addOutput(output)

    final class Recorder: NSObject, AVCaptureFileOutputRecordingDelegate {
        var finished = false
        var error: Error?
        var onStart: (() -> Void)?
        func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                        from connections: [AVCaptureConnection]) {
            onStart?()
        }
        func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                        from connections: [AVCaptureConnection], error: Error?) {
            self.error = error
            finished = true
        }
    }
    let recorder = Recorder()
    recorder.onStart = { log("recording started on \(device.localizedName)") }

    session.startRunning()
    output.startRecording(to: outURL, recordingDelegate: recorder)
    // Hitting maxRecordedDuration "fails" with a reached-limit error that
    // still writes a complete file; give it a little slack past the limit.
    let deadline = Date().addingTimeInterval(seconds + 10)
    while !recorder.finished, Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    if output.isRecording { output.stopRecording() }
    session.stopRunning()

    let written = FileManager.default.fileExists(atPath: outURL.path)
    log("finished: file \(written ? "written" : "missing")"
        + (recorder.error.map { " (\($0.localizedDescription))" } ?? ""))
    return written ? 0 : 1
}
