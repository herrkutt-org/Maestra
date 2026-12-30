import AVFoundation
import CoreMotion
import Photos
import SwiftUI
import UIKit

/// The few things that need UIKit, kept in one place.
@MainActor
enum Device {
    static func keepAwake(_ on: Bool) { UIApplication.shared.isIdleTimerDisabled = on }

    /// Lets the video be heard even when the ring switch is off, as video apps normally do.
    static func playSoundWhenSilenced() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    /// Plays the metronome from the speaker, or a connected one, while the phone's own microphone records.
    static func prepareToRecord(withMicrophone: Bool) throws {
        let audio = AVAudioSession.sharedInstance()
        if withMicrophone {
            try audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try audio.setCategory(.playback)
        }
        try audio.setActive(true)
    }

    static func finishedRecording() {
        playSoundWhenSilenced()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Asks only for permission to add, so Maestra never sees what is in the library.
    static func saveToPhotos(_ video: URL) async throws {
        let answer = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard answer == .authorized || answer == .limited else { throw PhotosRefused() }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: video)
        }
    }

    struct PhotosRefused: LocalizedError {
        var errorDescription: String? { "Maestra isn't allowed to add to Photos. You can allow it in Settings, or share the video instead." }
    }

    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// Lets a recording be saved even if the app is being closed.
    static func finishInBackground(_ work: @escaping @MainActor () async -> Void) {
        let id = UIApplication.shared.beginBackgroundTask(withName: "Saving recording")
        Task {
            await work()
            if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
        }
    }
}

/// Shows an AVPlayer's picture without any controls.
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    /// Holds the player only while on screen. Two screens can show the same video, but AVFoundation
    /// draws it in one place at a time.
    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var player: AVPlayer? { didSet { connect() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            connect()
        }

        private func connect() { (layer as? AVPlayerLayer)?.player = window == nil ? nil : player }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.player = player
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.player = player
    }
}

/// Shows what the camera sees.
struct PreviewSurface: UIViewRepresentable {
    let preview: AVCaptureVideoPreviewLayer

    final class LayerView: UIView {
        var preview: AVCaptureVideoPreviewLayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview?.frame = bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.preview = preview
        view.layer.addSublayer(preview)
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {}
}

/// Whether the phone is on something solid. A hand is never this still.
@MainActor
final class Steadiness {
    private let motion = CMMotionManager()
    private var movedAt = Date.distantPast

    func start() {
        guard motion.isGyroAvailable, !motion.isGyroActive else { return }
        motion.gyroUpdateInterval = 0.1
        motion.startGyroUpdates(to: .main) { [weak self] data, _ in
            guard let turn = data?.rotationRate else { return }
            MainActor.assumeIsolated {
                if (turn.x * turn.x + turn.y * turn.y + turn.z * turn.z).squareRoot() > 0.08 { self?.movedAt = Date() }
            }
        }
    }

    func stop() { motion.stopGyroUpdates() }

    var isSteady: Bool { Date().timeIntervalSince(movedAt) > 1.5 }
}
