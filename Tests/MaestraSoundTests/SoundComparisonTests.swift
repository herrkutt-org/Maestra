import Foundation
import Testing
@testable import MaestraSound

/// SIMULATED conducting: beats placed at known distances from known clicks, with a pattern effect and human scatter.
@Suite struct SoundComparisonTests {
    private func run(_ times: [Double]) -> [PulseRun] { [PulseRun(clicks: times.enumerated().map { .init(time: $1, index: $0) })] }

    private func conduct(_ clicks: [Double], seed: UInt64 = 1, offset: (Double) -> Double = { _ in 0 }) -> [Double] {
        var random = Seeded(state: seed)
        let pattern = [0.0, -0.03, 0.02, 0.035]
        return clicks.enumerated().map { $1 + pattern[$0 % 4] + offset($1) + random.spread(0.015) }
    }

    @Test(arguments: 1...20) func inTimeReportsNothing(seed: UInt64) throws {
        let clicks = SimulatedSound.steady(80, to: 60)
        let result = SoundComparison(runs: run(clicks), gesture: conduct(clicks, seed: seed))
        #expect(result.relation == .same && result.moments.isEmpty && result.changes.isEmpty)
        #expect(try abs(#require(result.usualGap)) < 0.03)
        #expect(try abs(#require(result.steadyTempo) - 80) < 0.1)
    }

    @Test func aSteadyGapIsNotAnError() throws {
        let clicks = SimulatedSound.steady(90, to: 60)
        let result = SoundComparison(runs: run(clicks), gesture: conduct(clicks) { _ in 0.12 })
        #expect(try result.moments.isEmpty && abs(#require(result.usualGap) - 0.12) < 0.03)
    }

    @Test(arguments: 1...20) func earlyAndLateAreToldApart(seed: UInt64) throws {
        let clicks = SimulatedSound.steady(80, to: 60)
        let result = SoundComparison(runs: run(clicks), gesture: conduct(clicks, seed: seed) { $0 < 20 ? 0 : $0 < 40 ? -0.12 : 0.12 })
        #expect(result.moments.count == 2)
        let early = try #require(result.moments.first), late = try #require(result.moments.last)
        #expect(early.change < -0.08 && abs(early.start - 20) < 3 && abs(early.end - 40) < 3)
        #expect(late.change > 0.08 && abs(late.start - 40) < 4 && late.end > 57)
    }

    @Test func halfAndDoubleAreACountingDifference() throws {
        let clicks = SimulatedSound.steady(120, to: 60)
        let everySecond = conduct(clicks.enumerated().filter { $0.offset % 2 == 0 }.map(\.element))
        let slow = SoundComparison(runs: run(clicks), gesture: everySecond)
        #expect(slow.relation == .clicksPerBeat(2) && slow.moments.isEmpty && slow.usualGap != nil)
        #expect(slow.points.allSatisfy { abs($0.soundTempo - 60) < 1 && abs($0.gestureTempo - 60) < 4 })
        let sparse = clicks.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let quick = SoundComparison(runs: run(sparse), gesture: conduct(clicks))
        #expect(quick.relation == .beatsPerClick(2) && quick.moments.isEmpty && quick.usualGap != nil)
    }

    @Test(arguments: [0, 2, 4]) func reactionToATempoChange(lag: Int) throws {
        for seed in UInt64(1)...10 {
            let before = SimulatedSound.steady(80, to: 30), step = before.count
            let clicks = before + (1...50).map { before.last! + 0.6 * Double($0) }
            // Keeps the old tempo for some beats, then joins the new one.
            let gesture = conduct(clicks.enumerated().map { i, time in
                i >= step && i < step + lag ? before.last! + 0.75 * Double(i - step + 1) : time
            }, seed: seed).sorted()
            let result = SoundComparison(runs: run(clicks), gesture: gesture)
            #expect(result.steadyTempo == nil && result.changes.count == 1)
            let change = try #require(result.changes.first)
            #expect(abs(change.from - 80) < 1 && abs(change.to - 100) < 1 && abs(change.time - before.last!) < 0.8)
            let beats = try #require(change.beatsToSettle, "seed \(seed)")
            #expect(abs(beats - lag) <= 1, "lag \(lag) seed \(seed) gave \(beats)")
        }
    }

    @Test func missedAndExtraBeatsDoNotCauseFalseMoments() throws {
        let clicks = SimulatedSound.steady(100, to: 60)
        for seed in UInt64(1)...10 {
            var gesture = conduct(clicks, seed: seed)
            for i in stride(from: 90, to: 5, by: -11) { gesture.remove(at: i) }
            gesture = (gesture + stride(from: 5.3, to: 55, by: 7.1)).sorted()
            let result = SoundComparison(runs: run(clicks), gesture: gesture)
            #expect(result.relation == .same && result.moments.isEmpty, "seed \(seed)")
        }
    }

    @Test func differentPulsesAreNotForcedTogether() {
        let result = SoundComparison(runs: run(SimulatedSound.steady(80, to: 60)), gesture: conduct(SimulatedSound.steady(104, to: 60)))
        #expect(result.relation == .unrelated && result.points.isEmpty && result.usualGap == nil && result.steadyTempo != nil)
    }

    @Test func gapsNearHalfABeatAreCalledUnclear() {
        // As in the first real metronome recording: drifting early until a whole beat ahead.
        let clicks = SimulatedSound.steady(80, to: 60)
        let result = SoundComparison(runs: run(clicks), gesture: conduct(clicks) { -0.75 * min(1, max(0, ($0 - 20) / 20)) })
        #expect(result.isUnclear && result.usualGap == nil && result.moments.isEmpty && result.points.isEmpty)
        #expect(result.steadyTempo != nil)
        let steady = SoundComparison(runs: run(clicks), gesture: conduct(clicks) { _ in 0.37 })
        #expect(steady.isUnclear)
    }

    @Test func tooManyMissingBeatsAreCalledUnclear() {
        let clicks = SimulatedSound.steady(80, to: 60)
        let gesture = conduct(clicks).enumerated().filter { $0.offset % 10 < 7 }.map(\.element)
        #expect(SoundComparison(runs: run(clicks), gesture: gesture).isUnclear)
        #expect(!SoundComparison(runs: run(clicks), gesture: conduct(clicks)).isUnclear)
    }

    @Test func aDrownedOutMetronomeCarriesOn() {
        let clicks = SimulatedSound.steady(80, to: 60), heard = clicks.filter { !(20.0...25.0).contains($0) }
        let parts = run(clicks.filter { $0 < 20 }) + run(clicks.filter { $0 > 25 })
        #expect(SoundComparison.joined(parts).count == 1)
        #expect(SoundComparison.Pulse(SoundComparison.joined(parts)[0]).times.count == clicks.count && heard.count < clicks.count)
        // Restarted out of step, so it is a separate stretch.
        #expect(SoundComparison.joined(run(clicks.filter { $0 < 20 }) + run(clicks.filter { $0 > 25 }.map { $0 + 0.3 })).count == 2)
    }

    @Test func oneLongBeatIsNotATempoChange() throws {
        let clicks = SimulatedSound.steady(80, to: 60).map { $0 < 30 ? $0 : $0 + 0.12 }
        let result = SoundComparison(runs: run(clicks), gesture: conduct(clicks))
        #expect(result.changes.isEmpty && result.moments.isEmpty)
        #expect(try abs(#require(result.steadyTempo) - 80) < 0.1)
    }

    @Test func tooLittleToCompare() {
        #expect(SoundComparison(runs: [], gesture: [1, 2, 3]).tempoRange == nil)
        let clicks = run(SimulatedSound.steady(80, to: 20))
        #expect(SoundComparison(runs: clicks, gesture: []).usualGap == nil)
        #expect(SoundComparison(runs: clicks, gesture: [1, 2, 3]).usualGap == nil)
    }

    @Test func aTempoJumpBetweenRunsIsOneChange() throws {
        let first = SimulatedSound.steady(80, to: 15), second = SimulatedSound.steady(100, from: 15.1, to: 30)
        let result = SoundComparison(runs: run(first) + run(second), gesture: conduct(first + second))
        #expect(result.changes.count == 1 && result.steadyTempo == nil)
    }
}
