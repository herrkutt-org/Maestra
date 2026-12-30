import Foundation
import SyntheticConductor
import Testing
@testable import MaestraMotion

@Suite struct BeatDetectorTests {
    /// The simulated conductor's exact path, without video, so only beat detection is under test.
    private func track(tempo: Double, seconds: Double = 12, fps: Double = 30, lost: Range<Double>? = nil) -> MotionTrack {
        let conductor = SyntheticConductor(tempo: tempo)
        let frames = (0..<Int(seconds * fps)).map { i -> FrameSample in
            let t = Double(i) / fps, p = conductor.wrists(at: t).right
            let visible = !(lost?.contains(t) ?? false)
            return FrameSample(time: t, leftWrist: nil,
                               rightWrist: visible ? .init(x: p.x / 1280, y: p.y / 720, confidence: 1) : nil,
                               shoulderWidth: SyntheticConductor.shoulderWidth)
        }
        return MotionTrack(width: 1280, height: 720, frames: frames)
    }

    @Test(arguments: [60.0, 90, 132], [30.0, 60])
    func findsEveryBeatAndTheTempo(tempo: Double, fps: Double) throws {
        let result = BeatDetector().analyse(track(tempo: tempo, fps: fps), hand: .right)
        // Beats at the very start and end of the clip have no movement on one side.
        let expected = Array(stride(from: 60 / tempo, to: 11.7, by: 60 / tempo))
        for time in expected {
            #expect(result.beats.contains { abs($0.time - time) < 0.04 }, "missed the beat at \(time)")
        }
        #expect(abs(result.beats.count - expected.count) <= 1)
        #expect(abs(try #require(result.tempo) - tempo) < tempo * 0.02)
        #expect(try #require(result.variation) < 0.05)
    }

    @Test func stillHandHasNoBeats() {
        let frames = (0..<300).map { i in
            FrameSample(time: Double(i) / 30, leftWrist: nil,
                        rightWrist: .init(x: 0.5, y: 0.5 + 0.004 * sin(Double(i)), confidence: 1), shoulderWidth: 144)
        }
        let result = BeatDetector().analyse(MotionTrack(width: 1280, height: 720, frames: frames), hand: .right)
        #expect(result.beats.isEmpty && result.tempo == nil)
    }

    @Test func tooFewBeatsGivesNoTempo() {
        #expect(BeatDetector().analyse(track(tempo: 90, seconds: 3), hand: .right).tempo == nil)
    }

    @Test func irregularBeatsGiveNoTempo() {
        // Bounces whose lengths keep changing between 0.4 and 1.5 seconds.
        let lengths = [0.4, 1.5, 0.7, 1.1, 0.45, 1.4, 0.8, 1.2, 0.5, 1.3]
        var frames: [FrameSample] = [], start = 0.0
        for length in lengths {
            for i in 0..<Int(length * 60) {
                let t = Double(i) / 60
                frames.append(.init(time: start + t, leftWrist: nil,
                                    rightWrist: .init(x: 0.5, y: 0.6 - 0.15 * sin(.pi * t / length), confidence: 1), shoulderWidth: 144))
            }
            start += length
        }
        let result = BeatDetector().analyse(MotionTrack(width: 1280, height: 720, frames: frames), hand: .right)
        #expect(result.beats.count >= 7 && result.tempo == nil)
    }

    @Test func lostTrackingDoesNotDistortTheTempo() throws {
        let result = BeatDetector().analyse(track(tempo: 90, lost: 4.0..<6.1), hand: .right)
        #expect(abs(try #require(result.tempo) - 90) < 2)
    }

    @Test func unevenLowPointsAndAMissedBeatDoNotBiasTheTempo() throws {
        // Gaps in a repeating long-short pattern averaging 0.6 s (100 bpm), with one beat left out.
        let gaps = [0.72, 0.54, 0.6, 0.54]
        var times = [0.0]
        for i in 0..<24 { times.append(times.last! + gaps[i % 4]) }
        times.remove(at: 10)
        var frames: [FrameSample] = []
        for (start, end) in zip(times, times.dropFirst()) {
            for t in stride(from: start, to: end - 0.001, by: 1.0 / 60) {
                frames.append(.init(time: t, leftWrist: nil,
                                    rightWrist: .init(x: 0.5, y: 0.6 - 0.15 * sin(.pi * (t - start) / (end - start)), confidence: 1),
                                    shoulderWidth: 144))
            }
        }
        let result = BeatDetector().analyse(MotionTrack(width: 1280, height: 720, frames: frames), hand: .right)
        #expect(abs(try #require(result.tempo) - 100) < 2)
    }

    /// Bounces 0.6 s apart; the bounce before each listed beat is shallow.
    private func bounces(depthBefore: (Int) -> Double, gap: (Int) -> Double = { _ in 0.6 }) -> BeatAnalysis {
        var frames: [FrameSample] = [], start = 0.0
        for i in 0..<20 {
            for t in stride(from: 0, to: gap(i) - 0.001, by: 1.0 / 60) {
                let lift = depthBefore(i) * sin(.pi * t / gap(i)) * SyntheticConductor.shoulderWidth / 720
                frames.append(.init(time: start + t, leftWrist: nil, rightWrist: .init(x: 0.5, y: 0.6 - lift, confidence: 1), shoulderWidth: 144))
            }
            start += gap(i)
        }
        return BeatDetector().analyse(MotionTrack(width: 1280, height: 720, frames: frames), hand: .right)
    }

    @Test func aShallowBeatIsRecoveredInADoubleGap() {
        let result = bounces { $0 == 9 ? 0.08 : 0.6 }
        #expect(result.beats.contains { abs($0.time - 5.4) < 0.08 } && result.beats.contains { abs($0.time - 6.0) < 0.08 })
        #expect(result.beats.count == 19)
    }

    @Test func oneLongBeatIsNotCountedAsTwo() throws {
        let result = bounces(depthBefore: { _ in 0.6 }, gap: { $0 % 4 == 0 ? 0.9 : 0.55 })
        let true60 = 60 / ((0.9 + 3 * 0.55) / 4)
        #expect(abs(try #require(result.tempo) - true60) < 3)
    }
}
