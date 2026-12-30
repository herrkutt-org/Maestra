import Foundation
import Testing
@testable import MaestraSound

@Suite struct ClickDetectorTests {
    private func detect(_ sound: SimulatedSound) async throws -> [PulseRun] { ClickDetector().runs(in: sound.envelope()) }

    @Test func savedSoundsGiveTheSameMetronome() {
        let envelope = SimulatedSound(duration: 30, clicks: SimulatedSound.steady(80, to: 30), noise: 0.05, notesPerSecond: 2).envelope()
        let detector = ClickDetector(), runs = detector.runs(in: envelope)
        #expect(!runs.isEmpty && detector.runs(from: detector.onsets(in: envelope, minimumSalience: 0.1)) == runs)
    }

    @Test func readsAFileWithoutShiftingTheTiming() async throws {
        let clicks = SimulatedSound.steady(120, to: 8)
        let url = try SimulatedSound(duration: 8, clicks: clicks).write()
        defer { try? FileManager.default.removeItem(at: url) }
        // More readers than processor cores, which once blocked them all.
        try await withThrowingTaskGroup(of: [PulseRun].self) { group in
            for _ in 0..<12 { group.addTask { try await ClickDetector().detect(url) } }
            for try await runs in group { #expect(runs.count == 1 && worstError(runs, clicks) < 0.003) }
        }
    }

    private func tempo(_ run: PulseRun) -> Double { 60 * Double(run.clicks.last!.index) / (run.end - run.start) }

    /// Largest distance from a detected click to a true one.
    private func worstError(_ runs: [PulseRun], _ truth: [Double]) -> Double {
        runs.flatMap(\.clicks).map { click in truth.map { abs($0 - click.time) }.min()! }.max() ?? .infinity
    }

    @Test(arguments: [40.0, 60, 80, 100, 140, 208]) func findsSteadyClicks(bpm: Double) async throws {
        let clicks = SimulatedSound.steady(bpm, to: 20)
        let runs = try await detect(SimulatedSound(duration: 20, clicks: clicks, accentEvery: 4))
        #expect(runs.count == 1)
        #expect(abs(tempo(try #require(runs.first)) - bpm) / bpm < 0.002)
        #expect(runs.flatMap(\.clicks).count >= clicks.count - 1)
        #expect(worstError(runs, clicks) < 0.003)
    }

    @Test func survivesNoiseAndOtherSounds() async throws {
        let clicks = SimulatedSound.steady(80, to: 30)
        let runs = try await detect(SimulatedSound(duration: 30, clicks: clicks, noise: 0.02, notesPerSecond: 1.5))
        #expect(!runs.isEmpty && runs.allSatisfy { abs(tempo($0) - 80) < 0.5 })
        #expect(runs.flatMap(\.clicks).count >= clicks.count * 8 / 10)
        #expect(worstError(runs, clicks) < 0.03)
    }

    @Test func followsAStepAndAGradualChange() async throws {
        let step = SimulatedSound.steady(80, to: 15) + SimulatedSound.steady(100, from: 15.1, to: 30)
        #expect(worstError(try await detect(SimulatedSound(duration: 30, clicks: step)), step) < 0.003)
        var gradual = [0.5]
        while gradual.last! < 28 { gradual.append(gradual.last! + 60 / (80 + 20 * min(1, max(0, (gradual.last! - 8) / 10)))) }
        let runs = try await detect(SimulatedSound(duration: 30, clicks: gradual))
        #expect(runs.count == 1 && runs[0].clicks.count >= gradual.count - 2)
    }

    @Test func missingClicksAreCountedNotInvented() async throws {
        var clicks = SimulatedSound.steady(100, to: 20)
        clicks.remove(at: 12)
        let runs = try await detect(SimulatedSound(duration: 20, clicks: clicks))
        #expect(runs.count == 1 && runs[0].clicks.count == clicks.count && runs[0].clicks.last!.index == clicks.count)
    }

    @Test func aPauseLeavesAnUnheardStretch() async throws {
        let clicks = SimulatedSound.steady(100, to: 12) + SimulatedSound.steady(100, from: 20.2, to: 32)
        let runs = try await detect(SimulatedSound(duration: 32, clicks: clicks))
        #expect(runs.count == 2 && runs[0].end < 12.1 && runs[1].start > 20)
    }

    @Test(arguments: 1...6) func unrelatedSoundsAreNotAMetronome(seed: UInt64) async throws {
        let runs = try await detect(SimulatedSound(duration: 40, clicks: [], notesPerSecond: 1.0 + Double(seed), seed: seed))
        #expect(runs.isEmpty)
    }

    @Test func silenceAndSilentVideos() async throws {
        #expect(try await detect(SimulatedSound(duration: 5, clicks: [], noise: 0)).isEmpty)
        #expect(try await detect(SimulatedSound(duration: 0.01, clicks: [])).isEmpty)
    }
}
