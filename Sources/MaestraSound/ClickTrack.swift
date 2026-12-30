import Foundation

/// The sound of a metronome, one bar at a time, ready to be played in a loop.
public struct ClickTrack: Equatable, Sendable {
    public static let tempos = 40...208
    public static let bars = 2...7

    public var tempo: Int
    public var beats: Int

    public init(tempo: Int, beats: Int) {
        self.tempo = min(max(tempo, Self.tempos.lowerBound), Self.tempos.upperBound)
        self.beats = min(max(beats, Self.bars.lowerBound), Self.bars.upperBound)
    }

    /// Length of one bar in seconds.
    public var barLength: Double { Double(beats) * 60 / Double(tempo) }

    /// One bar. The first beat is higher, so the start of the bar can be heard.
    public func bar(sampleRate: Double) -> [Float] {
        var samples = [Float](repeating: 0, count: Int((barLength * sampleRate).rounded()))
        for beat in 0..<beats {
            // Placed from the exact time, so rounding never adds up.
            let first = Int((Double(beat) * 60 / Double(tempo) * sampleRate).rounded())
            for (n, value) in Self.tone(pitch: beat == 0 ? 2400 : 1600, sampleRate: sampleRate).enumerated() where first + n < samples.count {
                samples[first + n] = value
            }
        }
        return samples
    }

    /// A sudden start, which can be timed exactly, and a short ring, which helps it carry across a room.
    public static func tone(pitch: Double, length: Double = 0.012, sampleRate: Double) -> [Float] {
        (0..<Int(length * 6 * sampleRate)).map { n in
            let t = Double(n) / sampleRate
            return Float(0.9 * sin(2 * .pi * pitch * t) * exp(-t / length) * min(1, t / 0.0005))
        }
    }

    /// Whether these samples, taken from the microphone, contain the metronome clearly enough to analyse later.
    /// It uses the same detector as the analysis, on fewer clicks.
    public func isHeard(in samples: [Float], sampleRate: Double) -> Bool {
        guard sampleRate > 0, samples.count > 1 else { return false }
        let step = sampleRate / SoundEnvelope.sampleRate
        let converted = (0..<Int(Double(samples.count - 1) / step)).map { n -> Float in
            let place = Double(n) * step, i = Int(place), part = Float(place - Double(i))
            return samples[i] * (1 - part) + samples[i + 1] * part
        }
        var builder = SoundEnvelope.Builder()
        builder.add(converted)
        var detector = ClickDetector()
        detector.minimumClicks = Self.clicksToCheck - 2
        return detector.runs(in: builder.finish()).contains { run in
            let last = run.clicks[run.clicks.count - 1]
            let heard = 60 * Double(last.index) / (last.time - run.clicks[0].time)
            return abs(heard / Double(tempo) - 1) < 0.02
        }
    }

    /// How many clicks to play when checking that the microphone hears them.
    public static let clicksToCheck = 8
}

extension [PulseRun] {
    /// Leaves out the clicks played before the conductor started.
    public func skippingCountIn(_ beats: Int) -> [PulseRun] {
        guard beats > 0, let first = first else { return self }
        let kept = first.clicks.filter { $0.index >= beats }
        guard let start = kept.first?.index else { return Array(dropFirst()) }
        return [PulseRun(clicks: kept.map { .init(time: $0.time, index: $0.index - start) })] + dropFirst()
    }
}
