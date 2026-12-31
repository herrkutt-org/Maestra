import Foundation
import Testing
@testable import MaestraMotion

/// Constructed body points with known angles. They test the calculation, not how well a real person is followed.
@Suite struct PostureTests {
    private struct Pose { var head = 0.0, tilt = 0.0, lean = 0.0 }

    private func track(seconds: Double = 20, faceSeen: Bool = true, noise: Double = 0, hipsSeen: Bool = true, _ pose: (Double) -> Pose) -> MotionTrack {
        let unit = 200.0, w = 1920.0, h = 1080.0
        var random = SystemRandomNumberGenerator()
        let frames = (0..<Int(seconds * 30)).map { i -> FrameSample in
            let t = Double(i) / 30, p = pose(t)
            func point(_ x: Double, _ y: Double) -> TrackedPoint {
                let jitter = { noise == 0 ? 0 : Double.random(in: -noise...noise, using: &random) }
                return .init(x: (x + jitter()) / w, y: (y + jitter()) / h, confidence: 0.9)
            }
            let tilt = p.tilt * .pi / 180, lean = p.lean * .pi / 180
            // The conductor faces the camera, so their left is on the right of the picture.
            let cx = 960 + 280 * sin(lean), cy = 700 - 280 * cos(lean)
            let dx = unit / 2 * cos(tilt), dy = unit / 2 * sin(tilt)
            let body = BodyPoints(
                nose: faceSeen ? point(cx, cy - 120 + p.head * unit) : nil, leftEar: faceSeen ? point(cx + 30, cy - 120) : nil,
                rightEar: faceSeen ? point(cx - 30, cy - 120) : nil, leftShoulder: point(cx + dx, cy + dy), rightShoulder: point(cx - dx, cy - dy),
                leftHip: hipsSeen ? point(1010, 700) : nil, rightHip: hipsSeen ? point(910, 700) : nil)
            return FrameSample(time: t, leftWrist: nil, rightWrist: nil, shoulderWidth: unit, body: body)
        }
        return MotionTrack(width: w, height: h, frames: frames)
    }

    private func analyse(_ track: MotionTrack) -> PostureReport { PostureAnalyser().analyse(track) }

    @Test func steadyPostureHasNoMomentsEvenWithJitter() {
        let report = analyse(track(noise: 4) { _ in Pose(head: 0.05, tilt: 3, lean: 2) })
        #expect(report.moments.isEmpty)
        #expect(report.measuredDuration > 18)
    }

    @Test(arguments: [
        (PostureReport.Kind.headLowered, 0.16, 0.0, 0.0), (.rightShoulderHigher, 0, 8, 0), (.leftShoulderHigher, 0, -8, 0),
        (.leanLeft, 0, 0, 8), (.leanRight, 0, 0, -8),
    ])
    func eachChangeIsNamedAndTimed(kind: PostureReport.Kind, head: Double, tilt: Double, lean: Double) throws {
        let report = analyse(track(noise: 2) { t in (8..<12).contains(t) ? Pose(head: head, tilt: tilt, lean: lean) : Pose() })
        #expect(report.moments.map(\.kind) == [kind])
        let moment = try #require(report.moments.first)
        #expect(abs(moment.start - 8) < 0.5 && abs(moment.end - 12) < 0.5)
        #expect(abs(report.fraction(kind) - 0.2) < 0.05)
    }

    @Test func aQuickNodIsIgnored() {
        #expect(analyse(track { t in (8..<8.6).contains(t) ? Pose(head: 0.2) : Pose() }).moments.isEmpty)
    }

    @Test func headIsJudgedGoingIntoAMoment() {
        let report = analyse(track { t in (8..<12).contains(t) ? Pose(head: 0.2) : Pose() })
        #expect(report.head(leadingTo: 5) == .raised)
        #expect(report.head(leadingTo: 10.5) == .lowered)
        #expect(report.head(leadingTo: 8.5) == .partlyLowered)
        // Too close to the start of the video to see what led up to it.
        #expect(report.head(leadingTo: 0.2) == nil)
        #expect(analyse(track(faceSeen: false) { _ in Pose() }).head(leadingTo: 5) == nil)
    }

    @Test func aTiltedCameraIsNotAPosture() {
        // Everything is turned by the same amount throughout.
        #expect(analyse(track { _ in Pose(tilt: 7, lean: -7) }).moments.isEmpty)
    }

    @Test func hiddenPartsAreNeverGuessed() {
        let noFace = analyse(track(faceSeen: false) { _ in Pose() })
        #expect(!noFace.points.isEmpty && noFace.points.allSatisfy { $0.headDrop == nil })
        let noHips = analyse(track(hipsSeen: false) { _ in Pose() })
        #expect(noHips.points.isEmpty && noHips.hasBody)
    }

    @Test func olderTrackingStillOpensAndSaysPostureIsMissing() throws {
        let old = #"{"time":0.5,"rightWrist":{"x":0.5,"y":0.5,"confidence":0.9},"shoulderWidth":200}"#
        let frame = try JSONDecoder().decode(FrameSample.self, from: Data(old.utf8))
        #expect(frame.body == nil && frame.rightWrist?.x == 0.5)
        #expect(!analyse(MotionTrack(width: 1920, height: 1080, frames: [frame])).hasBody)
    }

    @Test func postureIsDrawnOnlyWhenChosen() throws {
        let track = track(seconds: 1) { _ in Pose() }
        var style = OverlayStyle()
        style.showsLegend = false
        func greenAtShoulders(_ style: OverlayStyle) throws -> UInt8 {
            let image = try #require(OverlayRenderer(track: track, style: style).image(at: 0.5, size: CGSize(width: 1920, height: 1080)))
            let bytes = try #require(image.dataProvider?.data as Data?)
            return bytes[420 * image.bytesPerRow + 960 * 4 + 1]
        }
        #expect(try greenAtShoulders(style) == 0)
        style.showsPosture = true
        #expect(try greenAtShoulders(style) > 150)
    }
}

@Suite struct GestureSizeTests {
    /// Right hand traces an oval at 100 beats per minute; `scale` changes its size. Width 1.0 and height 0.6 shoulder widths.
    private func analyse(seconds: Double = 30, lost: Range<Double>? = nil, tempo: Double? = 100, _ scale: (Double) -> Double) -> GestureSize {
        let unit = 200.0, w = 1920.0, h = 1080.0
        let frames = (0..<Int(seconds * 30)).map { i -> FrameSample in
            let t = Double(i) / 30, a = 2 * Double.pi * t / 2.4, s = scale(t)
            let p = TrackedPoint(x: 0.4 + 0.5 * s * cos(a) * unit / w, y: 0.5 + 0.3 * s * sin(a) * unit / h, confidence: 1)
            let left = TrackedPoint(x: 0.6, y: 0.6, confidence: 1)
            return FrameSample(time: t, leftWrist: left, rightWrist: lost?.contains(t) == true ? nil : p, shoulderWidth: unit)
        }
        return GestureSizer().analyse(MotionTrack(width: w, height: h, frames: frames), dominant: .right, tempo: tempo)
    }

    @Test func measuresWidthAndHeightInShoulderWidths() throws {
        let size = analyse { _ in 1 }
        let usual = try #require(size.usual)
        #expect(abs(usual.width - 1) < 0.06 && abs(usual.height - 0.6) < 0.06)
        #expect(size.moments.isEmpty)
        #expect(size.nonDominant.joined().allSatisfy { $0.size < 0.01 })
    }

    @Test func largerAndSmallerPassagesAreFound() throws {
        let size = analyse { t in (6..<12).contains(t) ? 2 : (20..<26).contains(t) ? 0.5 : 1 }
        #expect(size.moments.map(\.isLarger) == [true, false])
        let larger = try #require(size.moments.first), smaller = try #require(size.moments.last)
        #expect(abs(larger.start - 6) < 1.3 && abs(larger.end - 12) < 1.3 && larger.ratio > 1.5)
        #expect(abs(smaller.start - 20) < 1.3 && abs(smaller.end - 26) < 1.3 && smaller.ratio < 0.65)
    }

    @Test func untrackedTimeIsLeftOut() {
        let size = analyse(lost: 10..<15) { _ in 1 }
        #expect(size.dominant.count == 2)
        #expect(!size.dominant.joined().contains { $0.time > 10.8 && $0.time < 14.2 })
    }

    @Test func tooLittleIsNotMeasured() {
        #expect(analyse(seconds: 5) { _ in 1 }.usual == nil)
        #expect(analyse(seconds: 1) { _ in 1 }.dominant.isEmpty)
    }
}

@Suite struct StartFinderTests {
    /// The right hand beats at 100 per minute except while still. Lowest points are the beats.
    private func starts(seconds: Double = 20, still: [Range<Double>], jitter: Double = 0.02) -> [Double] {
        let unit = 200.0, w = 1920.0, h = 1080.0
        let frames = (0..<Int(seconds * 30)).map { i -> FrameSample in
            let t = Double(i) / 30, held = still.first { $0.contains(t) }
            // Holding at the top of the gesture, then continuing from there.
            let moving = t - still.reduce(0) { $0 + max(0, min(t, $1.upperBound) - $1.lowerBound) }
            let y = -0.35 * cos(2 * Double.pi * moving / 0.6)
            let shake = held == nil ? 0 : jitter * sin(t * 9)
            let point = TrackedPoint(x: 0.4 + shake * unit / w, y: 0.5 + (y + shake) * unit / h, confidence: 1)
            return FrameSample(time: t, leftWrist: nil, rightWrist: point, shoulderWidth: unit)
        }
        let track = MotionTrack(width: w, height: h, frames: frames)
        return StartFinder().starts(in: track, hand: .right, beats: BeatDetector().analyse(track, hand: .right).beats)
    }

    @Test func findsTheOpeningAndARestart() throws {
        let found = starts(still: [0..<3, 9..<11])
        try #require(found.count == 2)
        #expect(abs(found[0] - 3.3) < 0.15 && abs(found[1] - 11.3) < 0.15)
    }

    @Test func aVideoThatBeginsMidGestureHasNoStart() { #expect(starts(still: []).isEmpty) }

    @Test func aBriefStopIsNotAStart() { #expect(starts(still: [6..<6.4]).isEmpty) }

    @Test func aHandThatNeverMovesHasNoStart() { #expect(starts(still: [0..<20]).isEmpty) }
}
