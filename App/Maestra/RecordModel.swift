import AVFoundation
import MaestraCapture
import MaestraMotion
import MaestraSound
import MaestraStore
import SwiftUI

enum ClickUse: String, CaseIterable, Identifiable {
    case off, countIn, throughout
    var id: Self { self }
    var title: String {
        switch self {
        case .off: return "Off"
        case .countIn: return "Count-in"
        case .throughout: return "Throughout"
        }
    }
}

/// Runs the recording screen: permission, checks, countdown, count-in, recording.
@MainActor
final class RecordModel: ObservableObject {
    enum Phase: Equatable { case starting, refused, setup, countdown(Int), recording, saving, failed(String) }
    enum ClickTest: Equatable { case untested, listening, heard, notHeard }

    @Published private(set) var phase = Phase.starting
    @Published private(set) var checks: [SetupMonitor.Check] = []
    @Published private(set) var isReady = false
    @Published private(set) var isSteady = true
    @Published private(set) var hasMicrophone = true
    @Published private(set) var frameRate = 60.0
    @Published private(set) var elapsed = 0.0
    @Published private(set) var clickTest = ClickTest.untested

    let camera = Camera()
    let preview: AVCaptureVideoPreviewLayer
    private let metronome = Metronome()
    private let steadiness = Steadiness()
    private let box: RecordingBox
    private var monitor = SetupMonitor()
    private var turning: AVCaptureDevice.RotationCoordinator?
    private var watching: Task<Void, Never>?
    private var work: Task<Void, Never>?
    private var recording: Recording?
    private var onFinished: ((Recording) -> Void)?
    private nonisolated(unsafe) var interruption: NSObjectProtocol?

    init(box: RecordingBox) {
        self.box = box
        preview = AVCaptureVideoPreviewLayer(session: camera.session)
        preview.videoGravity = .resizeAspect // shows exactly what will be recorded
        camera.onSetup = { [weak self] sample in Task { @MainActor in self?.add(sample) } }
        camera.onProblem = { [weak self] error in Task { @MainActor in self?.end(because: error) } }
        metronome.onInterrupted = { [weak self] in self?.clickStopped() }
        #if os(iOS)
        // A call, or another app taking the camera. What was recorded so far is kept.
        interruption = NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: camera.session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        #endif
    }

    deinit { if let interruption { NotificationCenter.default.removeObserver(interruption) } }

    var isBusy: Bool {
        switch phase {
        case .countdown, .recording, .saving: return true
        default: return false
        }
    }

    // MARK: Setup

    func open(front: Bool) async {
        phase = .starting
        guard await AVCaptureDevice.requestAccess(for: .video) else { phase = .refused; return }
        hasMicrophone = await AVCaptureDevice.requestAccess(for: .audio)
        await use(front: front)
    }

    func use(front: Bool) async {
        guard !isBusy else { return }
        do {
            try Device.prepareToRecord(withMicrophone: hasMicrophone)
            let started = try await camera.start(front: front, withSound: hasMicrophone)
            frameRate = started.frameRate
            turning = AVCaptureDevice.RotationCoordinator(device: started.device, previewLayer: preview)
            monitor = SetupMonitor()
            phase = .setup
            Device.keepAwake(true)
            watch()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func close() {
        watching?.cancel()
        work?.cancel()
        metronome.stop()
        steadiness.stop()
        camera.stop()
        Device.keepAwake(false)
        Device.finishedRecording()
    }

    /// Follows the way the phone is held, and whether it is still.
    private func watch() {
        watching?.cancel()
        steadiness.start()
        watching = Task {
            while !Task.isCancelled {
                if let turning {
                    let angle = turning.videoRotationAngleForHorizonLevelPreview
                    if let connection = preview.connection, connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
                        connection.videoRotationAngle = angle
                    }
                    if !isBusy { camera.turn(to: turning.videoRotationAngleForHorizonLevelCapture) }
                }
                if isSteady != steadiness.isSteady { isSteady = steadiness.isSteady }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    private func add(_ sample: SetupSample) {
        monitor.add(sample)
        if checks != monitor.checks { checks = monitor.checks }
        if isReady != monitor.isReady { isReady = monitor.isReady }
    }

    // MARK: The click

    func resetClickTest() { if clickTest != .listening { clickTest = .untested } }

    /// Plays a few clicks and checks that the microphone hears them well enough for the analysis.
    func testClick(_ track: ClickTrack) {
        guard phase == .setup, clickTest != .listening else { return }
        clickTest = .listening
        work = Task {
            do {
                try metronome.play(track, bars: nil)
                camera.startListening()
                let beat: Double = 60 / Double(track.tempo)
                let wait: Double = Double(ClickTrack.clicksToCheck) * beat + 0.5
                try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                metronome.stop()
                let heard = await camera.stopListening()
                let isHeard = await Task.detached { track.isHeard(in: heard.samples, sampleRate: heard.rate) }.value
                clickTest = isHeard ? .heard : .notHeard
            } catch {
                metronome.stop()
                _ = await camera.stopListening()
                clickTest = .untested
            }
        }
    }

    // MARK: Recording

    func record(_ track: ClickTrack, use: ClickUse, delay: Int, limit: Int?, dominant: Side, onFinished: @escaping (Recording) -> Void) {
        guard phase == .setup, clickTest != .listening else { return }
        self.onFinished = onFinished
        // Audible, because the conductor may be too far away to see the screen.
        phase = .countdown(delay)
        work = Task {
            do {
                for left in stride(from: delay, to: 0, by: -1) {
                    phase = .countdown(left)
                    try metronome.beep(last: left == 1)
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
                let new = Recording(dominant: dominant, tempo: use == .throughout ? track.tempo : nil, countIn: use == .off ? 0 : track.beats)
                let url = try box.begin(new)
                recording = new
                elapsed = 0
                try await camera.record(to: url) {
                    Task { @MainActor in self.started(track, use, limit) }
                }
            } catch {
                if Task.isCancelled { return }
                metronome.stop()
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Before recording begins, goes back to the setup.
    func cancelCountdown() {
        guard case .countdown = phase, recording == nil else { return }
        work?.cancel()
        metronome.stop()
        phase = .setup
    }

    /// The first frame is saved, so every click from here on is in the movie.
    private func started(_ track: ClickTrack, _ use: ClickUse, _ limit: Int?) {
        guard recording != nil else { return }
        phase = .recording
        if use != .off {
            do { try metronome.play(track, bars: use == .countIn ? 1 : nil) } catch { return end(because: error) }
        }
        let begin = Date()
        let countIn: Double = use == .off ? 0 : track.barLength
        let length: Double = limit.map { Double($0) + countIn } ?? Self.longest
        work = Task {
            while !Task.isCancelled {
                elapsed = Date().timeIntervalSince(begin)
                if elapsed >= length { return stop() }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    /// Half an hour. Longer videos would take very long to analyse.
    static let longest = 1800.0

    func stop() {
        if case .countdown = phase, recording == nil { return cancelCountdown() }
        guard let recording, phase != .saving else { return }
        phase = .saving
        work?.cancel()
        metronome.stop()
        Device.finishInBackground { [camera, box] in
            do {
                try await camera.finishRecording()
                self.recording = nil
                self.onFinished?(recording)
            } catch {
                // Whatever could be saved stays in the box and is offered on the home screen.
                if !FileManager.default.fileExists(atPath: box.video(for: recording).path) { try? box.remove(recording) }
                self.recording = nil
                self.phase = .failed(error.localizedDescription)
            }
        }
    }

    private func clickStopped() {
        if clickTest == .listening { work?.cancel(); clickTest = .untested }
        // Without the click the comparison would be wrong, so end here and keep what there is.
        if phase == .recording { stop() }
    }

    private func end(because error: Error) {
        guard recording != nil else { return }
        work?.cancel()
        metronome.stop()
        recording = nil
        phase = .failed(error.localizedDescription + " What was recorded before that may still be on the home screen.")
    }
}
