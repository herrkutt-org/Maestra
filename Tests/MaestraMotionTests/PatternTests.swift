import Foundation
import Testing
@testable import MaestraMotion

/// Constructed patterns with known shapes. They test the calculation, not how well a real person is followed.
@Suite struct PatternTests {
    private let beat = 0.6

    /// The right hand bounces on every beat and moves to a different place across for each beat of the bar.
    private func analyse(seconds: Double = 40, rate: Double = 30, across: [Double], rise: Double = 0.4, noise: Double = 0,
                         sinking: Double = 0, lost: Range<Double>? = nil, shoulders: Bool = true,
                         shape: (Double) -> [Double]? = { _ in nil }) -> BeatPattern {
        let unit = 200.0, w = 1920.0, h = 1080.0
        var random = SystemRandomNumberGenerator()
        let frames = (0..<Int(seconds * rate)).map { i -> FrameSample in
            let t = Double(i) / rate, places = shape(t) ?? across
            let count = Int(t / beat), part = t / beat - Double(count)
            let from = places[count % places.count], to = places[(count + 1) % places.count]
            let x = from + (to - from) * (1 - cos(.pi * part)) / 2
            let y = -rise * sin(.pi * part) + sinking * t / seconds
            let jitter = { noise == 0 ? 0 : Double.random(in: -noise...noise, using: &random) }
            let wrist = TrackedPoint(x: 0.5 + (x + jitter()) * unit / w, y: 0.6 + (y + jitter()) * unit / h, confidence: 1)
            let level = 0.6 - 0.8 * unit / h
            let body = BodyPoints(leftShoulder: .init(x: 0.55, y: level, confidence: 1), rightShoulder: .init(x: 0.45, y: level, confidence: 1))
            return FrameSample(time: t, leftWrist: nil, rightWrist: lost?.contains(t) == true ? nil : wrist, shoulderWidth: unit, body: shoulders ? body : nil)
        }
        let track = MotionTrack(width: w, height: h, frames: frames)
        return PatternAnalyser().analyse(track, hand: .right, beats: BeatDetector().analyse(track, hand: .right))
    }

    @Test(arguments: [([0.0], 1), ([0, 0.8], 2), ([0, 0.7, 0.3], 3), ([0, -0.5, 0.6, 0.2], 4)])
    func findsHowManyBeatsAreInTheBar(across: [Double], beats: Int) throws {
        let pattern = analyse(across: across, noise: 0.01)
        #expect(pattern.beatsPerBar == beats)
        #expect(pattern.changes.isEmpty)
        let example = try #require(pattern.example)
        #expect(abs(example.path.last!.time - example.start - Double(beats) * beat) < 0.2)
    }

    @Test func measuresHeightReboundAndSpeed() throws {
        let pattern = analyse(across: [0], rise: 0.4)
        #expect(abs(try #require(pattern.belowShoulders) - 0.8) < 0.05)
        #expect(try #require(pattern.spread) < 0.03)
        #expect(abs(try #require(pattern.rebound) - 0.4) < 0.05)
        // Up and down 0.4 in each 0.6 s beat is 1.33 a second. Measuring over a tenth of a second cuts the sharp turn at
        // each beat short: 2.1 a second at the turn, half lost for a sixth of the time, leaves about 1.15.
        #expect((1.1...1.2).contains(try #require(pattern.averageSpeed)))
    }

    @Test func frameRateDoesNotChangeTheResults() throws {
        let slow = analyse(rate: 30, across: [0, -0.5, 0.6, 0.2]), fast = analyse(rate: 60, across: [0, -0.5, 0.6, 0.2])
        #expect(abs(slow.rebound! - fast.rebound!) < 0.04)
        #expect(abs(slow.averageSpeed! - fast.averageSpeed!) < 0.1)
        #expect(abs(slow.fastSpeed! - fast.fastSpeed!) < 0.15)
        #expect(slow.beatsPerBar == fast.beatsPerBar)
    }

    @Test func beatsThatSinkAreShownAsSinking() {
        let pattern = analyse(across: [0], sinking: 0.5)
        #expect(pattern.levels.first!.offset > 0.15 && pattern.levels.last!.offset < -0.15)
        #expect(pattern.spread! > 0.15)
    }

    @Test func aPassageWithADifferentShapeIsFound() throws {
        let pattern = analyse(across: [0, -0.5, 0.6, 0.2], noise: 0.01) { t in (14.4..<19.2).contains(t) ? [0, 0.9, -0.9, -0.5] : nil }
        #expect(pattern.beatsPerBar == 4)
        #expect(!pattern.changes.isEmpty)
        #expect(pattern.changes.allSatisfy { $0.start > 11 && $0.end < 23 })
    }

    @Test func wanderingMovementHasNoBar() {
        var random = SystemRandomNumberGenerator()
        let places = (0..<70).map { _ in Double.random(in: -1...1, using: &random) }
        let pattern = analyse(across: places)
        #expect(pattern.beatsPerBar == nil && pattern.barDifference == nil && pattern.example == nil)
        #expect(pattern.rebound != nil)
    }

    @Test func missingPartsAreNotGuessed() {
        #expect(analyse(across: [0], shoulders: false).belowShoulders == nil)
        #expect(analyse(seconds: 3, across: [0]).isEmpty)
        let broken = analyse(across: [0, -0.5, 0.6, 0.2], lost: 15..<20)
        #expect(broken.beatsPerBar == 4)
        #expect(!broken.levels.contains { $0.time > 15.1 && $0.time < 19.9 })
    }
}
