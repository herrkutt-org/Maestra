import AVFoundation
import Combine
import MaestraMotion
import SwiftUI

/// Plays a session's video, with slow motion and exact stepping.
@MainActor
final class ReviewPlayer: ObservableObject {
    let player: AVPlayer
    let timeline: ReviewTimeline
    @Published private(set) var time = 0.0
    @Published private(set) var isPlaying = false
    @Published var speed = 1.0 {
        didSet { if isPlaying { player.rate = Float(speed) } }
    }
    private nonisolated(unsafe) var observer: Any?
    private var stopped: AnyCancellable?

    /// What is drawn over the video.
    @Published var style: OverlayStyle

    init(url: URL, timeline: ReviewTimeline, dominant: Side) {
        var style = OverlayStyle(dominant: dominant)
        style.showsLegend = false // the switches under the video explain the colours
        self.style = style
        self.timeline = timeline
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = .timeDomain // keeps the pitch in slow motion
        player = AVPlayer(playerItem: item)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] now in
            MainActor.assumeIsolated { self?.tick(now.seconds) }
        }
        // The video ended, or something else (such as a phone call) stopped it. The rate is read again on arrival,
        // because playback may have been restarted since.
        stopped = player.publisher(for: \.rate).receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying, self.player.rate == 0 else { return }
                self.isPlaying = false
            }
        }
    }

    deinit {
        if let observer { player.removeTimeObserver(observer) }
    }

    /// The moment on screen. While playing this is finer than `time`, so the traces move smoothly.
    var liveTime: Double { isPlaying ? player.currentTime().seconds : time }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        Device.playSoundWhenSilenced()
        if time >= timeline.duration - 0.05 { seek(to: 0) }
        player.rate = Float(speed)
        isPlaying = true
    }

    func pause() {
        guard isPlaying else { return }
        player.pause()
        isPlaying = false
        // Settle exactly on the frame being shown.
        time = player.currentTime().seconds
    }

    func seek(to target: Double) {
        time = min(max(target, 0), timeline.duration)
        // Just inside the frame, so rounding cannot show the one before.
        player.seek(to: CMTime(seconds: time + 0.001, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func play(from target: Double) {
        seek(to: target)
        play()
    }

    func stepFrame(_ forward: Bool) {
        pause()
        if let target = forward ? timeline.frame(after: time) : timeline.frame(before: time) { seek(to: target) }
    }

    func stepBeat(_ forward: Bool) {
        pause()
        if let target = forward ? timeline.beat(after: time) : timeline.beat(before: time) { seek(to: target) }
    }

    private func tick(_ now: Double) {
        guard isPlaying else { return }
        time = now
    }
}
