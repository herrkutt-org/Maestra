import Foundation
import Testing
@testable import MaestraSound

@Suite struct ClickTrackTests {
    /// The bar repeated, as the app plays it, with SIMULATED room noise and level.
    private func played(_ track: ClickTrack, bars: Int, rate: Double = 48_000, level: Float = 1, noise: Float = 0.002) -> [Float] {
        var random = Seeded(state: 3)
        return (0..<bars).flatMap { _ in track.bar(sampleRate: rate) }.map { $0 * level + noise * Float(random.unit() * 2 - 1) }
    }

    @Test(arguments: [40, 80, 97, 208], [2, 4, 7]) func isHeardAtItsOwnTempo(tempo: Int, beats: Int) {
        let track = ClickTrack(tempo: tempo, beats: beats)
        #expect(track.isHeard(in: played(track, bars: (ClickTrack.clicksToCheck + beats - 1) / beats), sampleRate: 48_000))
    }

    @Test func isHeardQuietly() {
        let track = ClickTrack(tempo: 80, beats: 4)
        #expect(track.isHeard(in: played(track, bars: 2, level: 0.05), sampleRate: 44_100 * 48 / 44.1))
    }

    @Test func silenceNoiseAndAnotherTempoAreNotHeard() {
        let track = ClickTrack(tempo: 80, beats: 4)
        #expect(!track.isHeard(in: [], sampleRate: 48_000))
        #expect(!track.isHeard(in: played(track, bars: 2, level: 0, noise: 0.05), sampleRate: 48_000))
        #expect(!track.isHeard(in: played(ClickTrack(tempo: 96, beats: 4), bars: 3), sampleRate: 48_000))
    }

    @Test func loopingDoesNotDrift() throws {
        // 97 does not divide evenly into samples.
        let track = ClickTrack(tempo: 97, beats: 4), rate = 44_100.0
        let whole = Double(track.bar(sampleRate: rate).count) / rate
        #expect(abs(whole - track.barLength) * 1000 < 0.02) // under 0.02 ms a bar
    }

    @Test func limitsWhatCanBeSet() {
        #expect(ClickTrack(tempo: 5, beats: 1) == ClickTrack(tempo: 40, beats: 2))
        #expect(ClickTrack(tempo: 500, beats: 12) == ClickTrack(tempo: 208, beats: 7))
    }

    @Test func leavesOutTheCountIn() {
        let clicks = SimulatedSound.steady(80, to: 30).enumerated().map { PulseRun.Click(time: $1, index: $0) }
        let record = SoundRecord(kind: .metronome, setting: 80, runs: [PulseRun(clicks: clicks)], countIn: 4)
        #expect(record.runs[0].clicks.first == PulseRun.Click(time: clicks[4].time, index: 0))
        #expect(record.runs[0].clicks.count == clicks.count - 4 && record.countIn == 4)
        #expect(SoundRecord(kind: .metronome, setting: 80, runs: [PulseRun(clicks: clicks)]).runs[0].clicks == clicks)
        #expect([PulseRun]().skippingCountIn(4).isEmpty)
    }

    @Test func readsRecordsFromBeforeCountIns() throws {
        let old = #"{"version":1,"kind":"metronome","setting":80,"runs":[]}"#
        #expect(try JSONDecoder().decode(SoundRecord.self, from: Data(old.utf8)).countIn == nil)
    }
}
