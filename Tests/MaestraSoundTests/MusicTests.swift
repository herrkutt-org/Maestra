import Foundation
import Testing
@testable import MaestraSound

/// SIMULATED music: drums, bass and chords whose exact beat times are known. Every player is a little early or late.
private struct SimulatedMusic {
    var beats: [Double]
    var seed: UInt64 = 1

    func samples() -> [Float] {
        var random = Seeded(state: seed)
        var out = (0..<Int((beats.last! + 1) * SimulatedSound.rate)).map { _ in Float(random.unit() - 0.5) * 0.004 }
        func add(_ time: Double, _ length: Double, _ level: Double, attack: Double, _ wave: (Double) -> Double) {
            let first = Int(max(0, time) * SimulatedSound.rate)
            for n in 0..<Int(length * SimulatedSound.rate) where first + n < out.count {
                let t = Double(n) / SimulatedSound.rate
                out[first + n] += Float(level * wave(t) * min(1, t / attack) * exp(-3 * t / length))
            }
        }
        func tone(_ pitch: Double) -> (Double) -> Double { { sin(2 * .pi * pitch * $0) + 0.5 * sin(4 * .pi * pitch * $0) + 0.3 * sin(6 * .pi * pitch * $0) } }
        for (i, pair) in zip(beats, beats.dropFirst()).enumerated() {
            let (time, length) = (pair.0, pair.1 - pair.0), root = [110.0, 146.8, 164.8, 98][i / 4 % 4]
            func loose() -> Double { (random.unit() - 0.5) * 0.024 }
            add(time + loose(), length * 0.9, 0.25, attack: 0.01, tone(root))
            for step in [2.0, 2.5, 3] { add(time + length / 2 + loose(), length * 0.4, 0.06, attack: 0.02, tone(root * step)) }
            add(time + loose(), length, 0.12, attack: 0.03, tone(root * [4, 5, 6, 4.5][Int(random.unit() * 4)]))
            if i % 2 == 1 { var hiss = Seeded(state: seed &+ UInt64(i)); add(time + loose(), 0.12, 0.15, attack: 0.001) { _ in hiss.unit() * 2 - 1 } }
        }
        return out
    }

    func strength() -> MusicBeatDetector.Strength {
        var builder = SoundEnvelope.Builder()
        builder.add(samples())
        return MusicBeatDetector.strength(builder.finish())
    }

    static func beats(_ count: Int, _ tempo: (Int) -> Double) -> [Double] {
        var time = 0.5
        return (0..<count).map { i in defer { time += 60 / tempo(i) }; return time }
    }
}

@Suite struct MusicTests {
    private func conduct(_ beats: [Double], offset: (Double) -> Double = { _ in 0 }) -> [Double] {
        var random = Seeded(state: 3)
        let pattern = [0.0, -0.03, 0.02, 0.035]
        return beats.enumerated().map { $1 + pattern[$0 % 4] + offset($1) + random.spread(0.015) }
    }

    @Test(arguments: [72.0, 112]) func findsTheBeat(tempo: Double) throws {
        let beats = SimulatedMusic.beats(Int(40 * tempo / 60)) { _ in tempo }
        let runs = MusicBeatDetector().runs(in: SimulatedMusic(beats: beats).strength())
        let result = SoundComparison(runs: runs, gesture: conduct(beats), kind: .recordedMusic)
        #expect(try abs(#require(result.steadyTempo) / tempo - 1) < 0.01)
        #expect(try abs(#require(result.usualGap)) < 0.05)
        #expect(result.moments.isEmpty && result.changes.isEmpty)
    }

    @Test func earlyAndLateAreToldApartInMusic() throws {
        let beats = SimulatedMusic.beats(100) { _ in 100 }
        let runs = MusicBeatDetector().runs(in: SimulatedMusic(beats: beats).strength())
        for change in [-0.14, 0.14] {
            let result = SoundComparison(runs: runs, gesture: conduct(beats) { $0 > 20 && $0 < 38 ? change : 0 }, kind: .recordedMusic)
            #expect(result.moments.count == 1)
            let moment = try #require(result.moments.first)
            #expect(abs(moment.change - change) < 0.04 && abs(moment.start - 20) < 3 && abs(moment.end - 38) < 3)
        }
    }

    @Test func findsATempoChangeAndTheReaction() throws {
        let beats = SimulatedMusic.beats(80) { $0 < 40 ? 90 : 112 }, step = beats[39]
        let runs = MusicBeatDetector().runs(in: SimulatedMusic(beats: beats).strength())
        func change(lag: Int) throws -> SoundComparison.TempoChange {
            let gesture = beats.enumerated().map { i, time in i >= 40 && i < 40 + lag ? step + Double(i - 39) * 60 / 90 : time }.sorted()
            let result = SoundComparison(runs: runs, gesture: conduct(gesture), kind: .recordedMusic)
            #expect(result.changes.count == 1 && result.steadyTempo == nil)
            return try #require(result.changes.first)
        }
        let together = try change(lag: 0), slow = try change(lag: 4)
        #expect(abs(together.from - 90) < 3 && abs(together.to - 112) < 3 && abs(together.time - step) < 2)
        #expect(try #require(together.beatsToSettle) <= 1)
        #expect(try #require(slow.beatsToSettle) >= 2)
    }

    /// Notes at random times have no beat, however busy they are.
    @Test(arguments: 1...4) func randomNotesHaveNoBeat(seed: UInt64) {
        var sound = SimulatedSound(duration: 45, clicks: [])
        sound.notesPerSecond = 3
        sound.seed = seed
        #expect(MusicBeatDetector().runs(in: MusicBeatDetector.strength(sound.envelope())).isEmpty)
    }

    @Test func silenceHasNoBeat() {
        #expect(MusicBeatDetector().runs(in: .init(start: 0, rate: 100, bands: [[], [], []])).isEmpty)
        let quiet = [Float](repeating: 0, count: 3000)
        #expect(MusicBeatDetector().runs(in: .init(start: 0, rate: 100, bands: [quiet, quiet, quiet])).isEmpty)
    }

    /// The music is heard in half beats, or only every second beat. Neither is a disagreement about tempo.
    @Test func countsMusicLikeTheConductor() throws {
        let halves = SimulatedSound.steady(160, to: 60), beats = halves.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
        func run(_ times: [Double]) -> [PulseRun] { [PulseRun(clicks: times.enumerated().map { .init(time: $1, index: $0) })] }
        let quick = SoundComparison(runs: run(halves), gesture: conduct(beats), kind: .recordedMusic)
        #expect(quick.recounted == [2] && quick.relation == .same && quick.moments.isEmpty)
        #expect(try abs(#require(quick.steadyTempo) - 80) < 1 && abs(#require(quick.usualGap)) < 0.03)
        let slow = SoundComparison(runs: run(beats), gesture: conduct(halves), kind: .recordedMusic)
        #expect(slow.recounted == [-2] && slow.relation == .same)
        #expect(try abs(#require(slow.steadyTempo) - 160) < 2)
    }

    @Test func aCountInIsOnlyLeftOutForAMetronome() {
        let run = PulseRun(clicks: (0..<20).map { .init(time: Double($0), index: $0) })
        #expect(SoundRecord(kind: .recordedMusic, setting: nil, runs: [run], countIn: 4).runs == [run])
        #expect(SoundRecord(kind: .metronome, setting: nil, runs: [run], countIn: 4).runs != [run])
    }
}
