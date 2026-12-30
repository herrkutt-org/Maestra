import Foundation
import Testing
@testable import MaestraMotion

@Suite struct HandComparatorTests {
    /// Right hand beats at 100 per minute; the left hand's offset from (0.7, 0.5) is given in shoulder widths.
    private func analyse(seconds: Double = 12, lost: Range<Double>? = nil,
                         left: (Double, SIMD2<Double>) -> SIMD2<Double>) -> HandRelationship {
        let unit = 200.0, w = 1920.0, h = 1080.0
        let frames = (0..<Int(seconds * 30)).map { i -> FrameSample in
            let t = Double(i) / 30, beat = 2 * Double.pi * t / 0.6
            let right = SIMD2(0.4 * sin(beat / 4), 0.35 * cos(beat))
            let other = left(t, right)
            func point(_ x: Double, _ p: SIMD2<Double>) -> TrackedPoint {
                .init(x: x + p.x * unit / w, y: 0.5 + p.y * unit / h, confidence: 1)
            }
            let hidden = lost?.contains(t) ?? false
            return FrameSample(time: t, leftWrist: hidden ? nil : point(0.7, other), rightWrist: point(0.3, right), shoulderWidth: unit)
        }
        return HandComparator().analyse(MotionTrack(width: w, height: h, frames: frames), dominant: .right)
    }

    @Test func mirrorImageIsMirroring() {
        #expect(analyse { _, r in SIMD2(-r.x, r.y) }.fraction(.mirroring) > 0.95)
    }

    @Test func smallerMirrorImageIsStillMirroring() {
        #expect(analyse { _, r in SIMD2(-r.x, r.y) * 0.5 }.fraction(.mirroring) > 0.95)
    }

    @Test func stillHandIsResting() {
        #expect(analyse { t, _ in SIMD2(0.03 * sin(t * 3), 0.03 * cos(t * 5)) }.fraction(.resting) > 0.95)
    }

    @Test func slowSustainedGestureIsIndependentNotResting() {
        // Rises by a quarter of a shoulder width each second.
        #expect(analyse { t, _ in SIMD2(0, -0.25 * t) }.fraction(.independent) > 0.95)
    }

    @Test func changesAreFoundAtTheRightTime() throws {
        let result = analyse { t, r in t < 6 ? .zero : SIMD2(-r.x, r.y) }
        #expect(result.spans.map(\.kind) == [.resting, .mirroring])
        #expect(abs(try #require(result.spans.first).end - 6) < 0.8)
    }

    @Test func untrackedTimeIsLeftOut() {
        let result = analyse(lost: 4..<7) { _, r in SIMD2(-r.x, r.y) }
        #expect(abs(result.measuredDuration - 9) < 0.3)
        #expect(!result.spans.contains { $0.start < 5.5 && $0.end > 5.5 })
    }

    @Test func noHandsGivesNoResult() {
        #expect(analyse(lost: 0..<20) { _, r in r }.spans.isEmpty)
    }
}
