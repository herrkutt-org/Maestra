import Foundation
import Testing
@testable import MaestraSound

/// SIMULATED conducting with known timing: a 4/4 shape whose inner beats move sideways, like the first real metronome recording.
@Suite struct BarPatternTests {
    private let clicks = SimulatedSound.steady(80, to: 62)
    private func run(_ times: [Double]) -> [PulseRun] { [PulseRun(clicks: times.enumerated().map { .init(time: $1, index: $0) })] }

    /// `late` gives how late the gesture is, in seconds, at each moment.
    private func path(_ clicks: [Double], seed: UInt64 = 1, height: Double = 1, late: (Double) -> Double = { _ in 0 }) -> [GesturePoint] {
        var random = Seeded(state: seed), points: [GesturePoint] = [], slow = 0.0
        let period = clicks[1] - clicks[0]
        for frame in 0..<Int((clicks.last! + 0.5) * 30) {
            let time = Double(frame) / 30, beat = (time - late(time) - clicks[0]) / period
            let part = (beat / 4 - (beat / 4).rounded(.down)) * 4
            slow = slow * 0.98 + random.spread(0.01)
            // Down, across, out, up. Only the first beat has much height.
            let across = [0.0, -0.5, 0.7, 0.1, 0.0], i = min(3, Int(part)), ease = (1 - cos((part - Double(i)) * .pi)) / 2
            let x = across[i] + (across[i + 1] - across[i]) * ease
            let lift = i == 3 ? 1.0 : 0.12
            let y = 0.2 - height * lift * sin((part - Double(i)) * .pi)
            points.append(GesturePoint(time: time, x: x + slow + random.spread(0.02), y: y + random.spread(0.02)))
        }
        return points
    }

    /// Only some beats are found, as with real sideways beats.
    private func beats(_ clicks: [Double], late: (Double) -> Double = { _ in 0 }) -> [Double] {
        clicks.enumerated().filter { $0.offset % 4 != 2 }.map { $1 + late($1) }
    }

    @Test(arguments: UInt64(1)...4) func followsEarlyThenLateWithoutSlipping(seed: UInt64) throws {
        // Drifts a whole beat early, then comes back to half a beat early.
        let late: (Double) -> Double = { $0 < 20 ? 0 : $0 < 38 ? -0.75 * ($0 - 20) / 18 : max(-0.75, -0.75 + ($0 - 38) * 0.08) + ($0 > 42.7 ? -0.08 * ($0 - 42.7) : 0) }
        let result = SoundComparison(runs: run(clicks), gesture: beats(clicks, late: late), path: path(clicks, seed: seed, late: late))
        #expect(result.usesBarPattern && !result.isUnclear && result.relation == .same)
        #expect(result.usualGap == nil)
        let errors = result.points.map { abs($0.gap - late($0.time)) }.sorted()
        #expect(errors[errors.count / 2] < 0.05 && errors[errors.count * 9 / 10] < 0.12, "\(errors[errors.count * 9 / 10])")
        let first = try #require(result.moments.first), last = try #require(result.moments.last)
        #expect(first.change < -0.6 && first.start > 20, "\(result.moments)")
        #expect(first.start < 27 && !first.isHalfway)
        #expect(last.isHalfway && last.end > 58)
    }

    @Test func tellsDeliberatelyEarlyFromLate() throws {
        let late: (Double) -> Double = { $0 < 20 ? 0 : $0 < 40 ? -0.2 : 0.2 }
        let result = SoundComparison(runs: run(clicks), gesture: beats(clicks, late: late), path: path(clicks, late: late))
        #expect(result.usesBarPattern && result.moments.count == 2)
        #expect(try #require(result.moments.first).change < -0.13 && #require(result.moments.last).change > 0.13)
        #expect(result.moments.allSatisfy { !$0.isHalfway })
    }

    @Test func steadyConductingReportsNoMoments() throws {
        for seed in UInt64(1)...4 {
            let result = SoundComparison(runs: run(clicks), gesture: beats(clicks), path: path(clicks, seed: seed))
            #expect(result.usesBarPattern && result.moments.isEmpty, "seed \(seed)")
        }
    }

    @Test func copesWithMissingFramesAndGlitches() throws {
        var points = path(clicks).filter { !(25.0...27.5).contains($0.time) }
        for i in stride(from: 40, to: points.count, by: 97) { points[i].y += 1.5 }
        let result = SoundComparison(runs: run(clicks), gesture: beats(clicks), path: points)
        #expect(result.usesBarPattern && result.moments.isEmpty)
    }

    @Test func aShapelessGestureStaysUnclear() {
        for seed in UInt64(1)...5 {
            var random = Seeded(state: seed), x = 0.0, y = 0.0
            let wander = (0..<1860).map { i -> GesturePoint in
                x = x * 0.97 + random.spread(0.1)
                y = y * 0.97 + random.spread(0.1)
                return GesturePoint(time: Double(i) / 30, x: x, y: y)
            }
            let result = SoundComparison(runs: run(clicks), gesture: beats(clicks), path: wander)
            #expect(result.isUnclear && !result.usesBarPattern && result.usualGap == nil, "seed \(seed)")
        }
    }

    @Test func anotherTempoIsNotCalledEarlyOrLate() throws {
        // 84 against 80 gains a beat every 15 seconds.
        let own = SimulatedSound.steady(84, to: 62)
        let result = SoundComparison(runs: run(clicks), gesture: own, path: path(own))
        #expect(!result.usesBarPattern && result.moments.isEmpty)
    }

    @Test func findsBarsOfThree() throws {
        let points = (0..<1860).map { i -> GesturePoint in
            let turn = 2 * Double.pi * (Double(i) / 30 - clicks[0]) / 0.75 / 3
            return GesturePoint(time: Double(i) / 30, x: sin(turn), y: 0.4 * cos(turn) + 0.3 * cos(2 * turn))
        }
        let pattern = try #require(BarPattern.find(path: points, times: clicks))
        #expect(pattern.bar == 3 && pattern.likeness > 0.95)
        #expect(pattern.shift.max()! - pattern.shift.min()! < 0.1)
    }
}
