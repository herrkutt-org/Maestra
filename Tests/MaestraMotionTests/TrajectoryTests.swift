import CoreGraphics
import Foundation
import Testing
@testable import MaestraMotion

private func frames(_ count: Int, fps: Double = 60, right: (Int) -> TrackedPoint?) -> [FrameSample] {
    (0..<count).map { FrameSample(time: Double($0) / fps, leftWrist: nil, rightWrist: right($0), shoulderWidth: 200) }
}
private let builder = TrajectoryBuilder(width: 1920, height: 1080)

@Suite struct TrajectoryTests {
    @Test func missingHandIsReportedNotInvented() {
        let hand = builder.build(.left, from: frames(30) { _ in .init(x: 0.5, y: 0.5, confidence: 1) })
        #expect(hand.segments.isEmpty)
        #expect(hand.coverage == 0)
    }

    @Test func longGapBreaksTheLine() {
        let hand = builder.build(.right, from: frames(60) { (20..<40).contains($0) ? nil : .init(x: 0.5, y: 0.5, confidence: 1) })
        #expect(hand.segments.count == 2)
        #expect(abs(hand.coverage - 40.0 / 60) < 1e-9)
    }

    @Test func lowConfidenceCountsAsMissing() {
        let hand = builder.build(.right, from: frames(30) { _ in .init(x: 0.5, y: 0.5, confidence: 0.1) })
        #expect(hand.segments.isEmpty)
    }

    @Test func briefLeftRightSwapIsDiscarded() {
        let hand = builder.build(.right, from: frames(60) {
            .init(x: (30...31).contains($0) ? 0.7 : 0.3, y: 0.5, confidence: 1)
        })
        #expect(hand.segments.joined().allSatisfy { abs($0.x - 0.3) < 1e-6 })
    }

    @Test func smoothingReducesJitterWithoutDelayingTheBeat() {
        // A 2 Hz beat with alternating noise; its lowest point is at 0.25 s.
        let noise = 0.004
        func truth(_ t: Double) -> Double { 0.5 - 0.1 * cos(2 * .pi * 2 * t) }
        let hand = builder.build(.right, from: frames(31) { i in
            .init(x: 0.5, y: truth(Double(i) / 60) + (i % 2 == 0 ? noise : -noise), confidence: 1)
        })
        let path = hand.segments[0]
        let error = path.map { abs($0.y - truth($0.time)) }.reduce(0, +) / Double(path.count)
        #expect(error < noise * 0.6)
        let lowest = path.max { $0.y < $1.y }!.time
        #expect(abs(lowest - 0.25) <= 1.5 / 60)
    }

    @Test func emptyVideoIsSafe() {
        let track = MotionTrack(width: 1920, height: 1080, frames: [])
        #expect(track.left.coverage == 0 && track.right.segments.isEmpty)
    }
}

@Suite struct ConductorSelectorTests {
    @Test func staysWithTheConductorWhenSomeoneLargerWalksIn() {
        var selector = ConductorSelector()
        let conductor = ConductorSelector.Candidate(centre: .init(x: 900, y: 300), size: 400)
        let student = ConductorSelector.Candidate(centre: .init(x: 200, y: 300), size: 100)
        let passerby = ConductorSelector.Candidate(centre: .init(x: 300, y: 300), size: 900)
        #expect(selector.select(from: [student, conductor], at: 0) == 1)
        #expect(selector.select(from: [passerby, conductor], at: 0.03) == 1)
        #expect(selector.select(from: [passerby], at: 0.06) == nil)
    }
}
