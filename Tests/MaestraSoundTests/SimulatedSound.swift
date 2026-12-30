import AVFoundation
import Foundation
@testable import MaestraSound

/// SIMULATED recordings with exactly known click times.
struct SimulatedSound {
    var duration: Double
    var clicks: [Double]
    var clickLevel: Float = 0.5
    /// Every nth click is higher and louder, as on many metronomes.
    var accentEvery = 0
    var noise: Float = 0.002
    /// Room echo.
    var echo: Float = 0.3
    /// Notes with random starts, standing in for unrelated sounds.
    var notesPerSecond = 0.0
    var noteLevel: Float = 0.2
    var seed: UInt64 = 1

    static let rate = 22_050.0

    static func steady(_ tempo: Double, from start: Double = 0.5, to end: Double) -> [Double] {
        Array(stride(from: start, to: end, by: 60 / tempo))
    }

    func samples() -> [Float] {
        var random = Seeded(state: seed)
        var out = (0..<Int(duration * Self.rate)).map { _ in noise * Float(random.unit() * 2 - 1) }
        func add(_ start: Double, pitch: Double, decay: Double, level: Float, attack: Double) {
            let first = Int(start * Self.rate)
            for n in 0..<Int(decay * 6 * Self.rate) where first + n < out.count && first + n >= 0 {
                let t = Double(n) / Self.rate
                out[first + n] += level * Float(sin(2 * .pi * pitch * t) * exp(-t / decay) * min(1, t / attack))
            }
        }
        for (i, time) in clicks.enumerated() {
            let accent = accentEvery > 0 && i % accentEvery == 0
            for (delay, share) in [(0.0, Float(1)), (0.023, echo), (0.041, echo * 0.6), (0.075, echo * 0.4)] where share > 0 {
                add(time + delay, pitch: accent ? 2400 : 1600, decay: 0.008, level: clickLevel * share * (accent ? 1.5 : 1), attack: 0.0003)
            }
        }
        for _ in 0..<Int(notesPerSecond * duration) {
            add(random.unit() * duration, pitch: 220 * pow(2, random.unit() * 2.5), decay: 0.2, level: noteLevel * Float(0.4 + random.unit()), attack: 0.01)
        }
        return out
    }

    func envelope() -> SoundEnvelope {
        var builder = SoundEnvelope.Builder()
        builder.add(samples())
        return builder.finish()
    }

    func write() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sound-\(UUID().uuidString).wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let samples = samples()
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        for (i, value) in samples.enumerated() { buffer.floatChannelData![0][i] = value }
        try file.write(from: buffer)
        return url
    }
}

struct Seeded {
    var state: UInt64
    mutating func unit() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 33) / Double(1 << 31)
    }
    /// Roughly normal, with the given spread.
    mutating func spread(_ size: Double) -> Double { ((0..<12).reduce(0.0) { sum, _ in sum + unit() } - 6) * size }
}
