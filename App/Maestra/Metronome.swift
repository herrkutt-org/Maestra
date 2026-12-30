import AVFoundation
import MaestraSound

/// Plays the click and the countdown.
@MainActor
final class Metronome {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    private nonisolated(unsafe) var change: NSObjectProtocol?
    /// The sound stopped because headphones, a speaker or a call changed where it goes.
    var onInterrupted: (() -> Void)?

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        change = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying else { return }
                self.stop()
                self.onInterrupted?()
            }
        }
    }

    deinit { if let change { NotificationCenter.default.removeObserver(change) } }

    private(set) var isPlaying = false

    /// Plays one bar of count-in, then keeps going if asked. Each bar follows the last without a gap.
    func play(_ track: ClickTrack, bars: Int?) throws {
        try prepare()
        let bar = buffer(track.bar(sampleRate: format.sampleRate))
        if let bars {
            for _ in 0..<bars { node.scheduleBuffer(bar) }
        } else {
            node.scheduleBuffer(bar, at: nil, options: .loops)
        }
        node.play()
        isPlaying = true
    }

    /// One lower note, so the countdown can't be mistaken for the click.
    func beep(last: Bool) throws {
        try prepare()
        node.scheduleBuffer(buffer(ClickTrack.tone(pitch: last ? 1000 : 700, length: 0.05, sampleRate: format.sampleRate)))
        node.play()
    }

    func stop() {
        isPlaying = false
        node.stop()
        engine.stop()
    }

    private func prepare() throws {
        node.stop()
        if !engine.isRunning { try engine.start() }
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}
