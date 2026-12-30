import AVFoundation
import MaestraCapture

/// The camera and microphone. Frames are checked during setup and written to a movie while recording. Nothing leaves the phone.
///
/// Settings change on `control`; samples arrive on `samples`, which alone touches the movie.
final class Camera: NSObject, @unchecked Sendable {
    enum Problem: LocalizedError {
        case noCamera
        var errorDescription: String? { "The camera could not be started." }
    }

    let session = AVCaptureSession()
    private let control = DispatchQueue(label: "camera.control")
    private let samples = DispatchQueue(label: "camera.samples")
    private let looking = DispatchQueue(label: "camera.looking", qos: .utility)
    private let picture = AVCaptureVideoDataOutput()
    private let sound = AVCaptureAudioDataOutput()

    // Set before the camera starts. Called from the queues above.
    var onSetup: (@Sendable (SetupSample) -> Void)?
    var onProblem: (@Sendable (Error) -> Void)?

    // Used only on `samples`.
    private var writer: MovieWriter?
    private var onStart: (@Sendable () -> Void)?
    private var isLooking = false
    private var lastLook = 0.0
    private var heard: [Float]?
    private var heardRate = 0.0

    /// Starts the camera and returns it, with the frame rate that was available.
    func start(front: Bool, withSound: Bool) async throws -> (device: AVCaptureDevice, frameRate: Double) {
        try await withCheckedThrowingContinuation { done in
            control.async {
                do { done.resume(returning: try self.configure(front: front, withSound: withSound)) } catch { done.resume(throwing: error) }
            }
        }
    }

    func stop() { control.async { self.session.stopRunning() } }

    private func configure(front: Bool, withSound: Bool) throws -> (AVCaptureDevice, Double) {
        session.beginConfiguration()
        var isOpen = true
        defer { if isOpen { session.commitConfiguration() } }
        #if os(iOS)
        // The app sets up sound itself, so that the metronome can play while the microphone records.
        session.automaticallyConfiguresApplicationAudioSession = false
        #endif
        session.inputs.forEach(session.removeInput)
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back) else { throw Problem.noCamera }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw Problem.noCamera }
        session.addInput(input)
        if withSound, let microphone = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: microphone), session.canAddInput(input) {
            session.addInput(input)
        }
        if session.outputs.isEmpty {
            picture.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            picture.setSampleBufferDelegate(self, queue: samples)
            sound.setSampleBufferDelegate(self, queue: samples)
            guard session.canAddOutput(picture) else { throw Problem.noCamera }
            session.addOutput(picture)
            if session.canAddOutput(sound) { session.addOutput(sound) }
        }
        let frameRate = Self.choose1080p(device)
        if let connection = picture.connection(with: .video) {
            // Left must stay left, so the movie is never mirrored.
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            #if os(iOS)
            // It would crop the picture, and a tripod makes it unnecessary.
            if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
            #endif
        }
        // A camera that follows the conductor would hide their real movement.
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
        session.commitConfiguration()
        isOpen = false
        if !session.isRunning { session.startRunning() }
        return (device, frameRate)
    }

    /// 1080p at 60 frames a second, or the nearest the camera offers.
    private static func choose1080p(_ device: AVCaptureDevice) -> Double {
        func rate(_ format: AVCaptureDevice.Format) -> Double { min(60, format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0) }
        let formats = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription), type = CMFormatDescriptionGetMediaSubType($0.formatDescription)
            return size.width == 1920 && size.height == 1080
                && [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange].contains(type)
        }
        guard let best = formats.max(by: { rate($0) < rate($1) }), (try? device.lockForConfiguration()) != nil else {
            return device.activeFormat.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        }
        defer { device.unlockForConfiguration() }
        device.activeFormat = best
        let duration = CMTime(value: 1, timescale: CMTimeScale(rate(best)))
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        return rate(best)
    }

    /// Keeps the picture upright as the phone turns. Ignored while recording, because a movie can't change shape.
    func turn(to angle: CGFloat) {
        control.async {
            guard let connection = self.picture.connection(with: .video), connection.isVideoRotationAngleSupported(angle),
                  connection.videoRotationAngle != angle, self.samples.sync(execute: { self.writer == nil }) else { return }
            connection.videoRotationAngle = angle
        }
    }

    // MARK: Recording

    /// `onStart` is called when the first frame has been written.
    func record(to url: URL, onStart: @escaping @Sendable () -> Void) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            control.async {
                let hasSound = self.sound.connection(with: .audio)?.isActive == true
                let video = self.picture.recommendedVideoSettingsForAssetWriter(writingTo: .mov) ?? [:]
                let audio = hasSound ? self.sound.recommendedAudioSettingsForAssetWriter(writingTo: .mov) : nil
                self.samples.async {
                    do {
                        self.writer = try MovieWriter(url: url, video: video, audio: audio)
                        self.onStart = onStart
                        done.resume()
                    } catch {
                        done.resume(throwing: error)
                    }
                }
            }
        }
    }

    func finishRecording() async throws {
        let writer = await withCheckedContinuation { done in
            samples.async {
                done.resume(returning: self.writer)
                self.writer = nil
                self.onStart = nil
            }
        }
        try await writer?.finish()
    }

    // MARK: Listening for the metronome

    func startListening() { samples.async { self.heard = [] } }

    func stopListening() async -> (samples: [Float], rate: Double) {
        await withCheckedContinuation { done in
            samples.async {
                done.resume(returning: (self.heard ?? [], self.heardRate))
                self.heard = nil
            }
        }
    }
}

extension Camera: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === sound {
            try? writer?.add(audio: sample) // a failure also stops the picture, which reports it
            if heard != nil { listen(sample) }
        } else if let writer {
            do {
                if try writer.add(video: sample) {
                    onStart?()
                    onStart = nil
                }
            } catch {
                self.writer = nil
                onProblem?(error)
            }
        } else {
            look(sample)
        }
    }

    /// Checks about four frames a second, one at a time, to keep the phone cool.
    private func look(_ sample: CMSampleBuffer) {
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        guard !isLooking, time - lastLook >= 0.25, let image = CMSampleBufferGetImageBuffer(sample) else { return }
        isLooking = true
        lastLook = time
        looking.async {
            if let found = try? SetupSample(image, time: time) { self.onSetup?(found) }
            self.samples.async { self.isLooking = false }
        }
    }

    private func listen(_ sample: CMSampleBuffer) {
        guard let description = CMSampleBufferGetFormatDescription(sample) else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description), count = CMSampleBufferGetNumSamples(sample)
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(count), into: buffer.mutableAudioBufferList) == noErr else { return }
        heardRate = format.sampleRate
        // The first channel is enough.
        if let floats = buffer.floatChannelData {
            heard?.append(contentsOf: (0..<count).map { floats[0][$0 * buffer.stride] })
        } else if let shorts = buffer.int16ChannelData {
            heard?.append(contentsOf: (0..<count).map { Float(shorts[0][$0 * buffer.stride]) / 32_768 })
        }
    }
}
