import Foundation

/// How the head, shoulders and upper body were held. Everything is compared with what was usual in the same video,
/// because the camera's height and angle, clothing and natural build all change the plain figures.
public struct PostureReport: Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case headLowered, leftShoulderHigher, rightShoulderHigher, leanLeft, leanRight
    }

    /// Averaged over about a second.
    public struct Point: Sendable {
        public var time: Double
        /// How far the nose is below the ears, in shoulder widths, beyond this conductor's raised head. Nil if the face was hidden.
        public var headDrop: Double?
        /// Degrees from the usual shoulder line. Positive when the conductor's right shoulder is higher.
        public var shoulderTilt: Double
        /// Degrees from the usual line between hips and shoulders. Positive towards the conductor's left.
        public var lean: Double
    }

    public struct Moment: Equatable, Sendable {
        public var kind: Kind
        public var start: Double
        public var end: Double
        public var duration: Double { end - start }
    }

    public var points: [Point] = []
    public var moments: [Moment] = []
    /// False for sessions tracked before body points were saved.
    public var hasBody = false
    /// Seconds in which the shoulders and hips could be measured.
    public var measuredDuration = 0.0

    /// How far the nose must drop to count as lowered, in shoulder widths.
    var headLimit = 0.0

    public enum Head: Sendable { case raised, partlyLowered, lowered }

    /// The head from a second before a moment until just after it. Nil if it couldn't be followed there.
    public func head(leadingTo time: Double) -> Head? {
        let near = points.filter { $0.time >= time - 1 && $0.time <= time + 0.25 }.compactMap(\.headDrop)
        guard near.count >= 3 else { return nil }
        let lowered = near.filter { $0 > headLimit }.count
        return lowered == 0 ? .raised : lowered == near.count ? .lowered : .partlyLowered
    }

    /// Share of the measured time, 0...1.
    public func fraction(_ kinds: Kind...) -> Double {
        guard measuredDuration > 0 else { return 0 }
        return min(1, moments.filter { kinds.contains($0.kind) }.reduce(0) { $0 + $1.duration } / measuredDuration)
    }
}

public struct PostureAnalyser: Sendable {
    /// Seconds between results, and the window each one averages.
    var step = 0.25, window = 1.0
    /// Shoulder widths. On the first real clips a raised head stayed within about 0.07 and looking down was 0.12 or more.
    var headLimit = 0.09
    /// Degrees from usual, for the shoulders and the lean.
    var angleLimit = 4.0
    var shortestMoment = 1.5
    var minimumConfidence = 0.3
    /// Less than this is too little to say what was usual.
    var minimumDuration = 5.0

    public init() {}

    private struct Reading { var time: Double; var head: Double?; var tilt: Double; var lean: Double }

    public func analyse(_ track: MotionTrack) -> PostureReport {
        var report = PostureReport()
        report.headLimit = headLimit
        report.hasBody = track.frames.contains { $0.body != nil }
        guard report.hasBody, let first = track.frames.first?.time, let last = track.frames.last?.time else { return report }
        let readings = track.frames.compactMap { reading($0, in: track) }

        var averaged: [Reading] = []
        var low = 0, all = 0
        var time = first + window / 2
        while time <= last - window / 2 + 1e-9 {
            while low < readings.count, readings[low].time < time - window / 2 { low += 1 }
            while all < track.frames.count, track.frames[all].time < time - window / 2 { all += 1 }
            let near = readings[low...].prefix { $0.time <= time + window / 2 }
            let expected = track.frames[all...].prefix { $0.time <= time + window / 2 }.count
            // Half the frames or more, so one lucky frame can't stand for a second.
            if near.count >= 3, near.count * 2 >= expected {
                let heads = near.compactMap(\.head)
                averaged.append(Reading(time: time, head: heads.count * 2 >= expected ? Self.median(heads) : nil,
                                        tilt: Self.median(near.map(\.tilt)), lean: Self.median(near.map(\.lean))))
            }
            time += step
        }
        report.measuredDuration = Double(averaged.count) * step
        guard report.measuredDuration >= minimumDuration else { return report }

        let tilt = Self.median(averaged.map(\.tilt)), lean = Self.median(averaged.map(\.lean))
        // A raised head: the level it is at or above for a fifth of the time.
        let heads = averaged.compactMap(\.head).sorted()
        let raised = heads.isEmpty ? 0 : heads[heads.count / 5]
        report.points = averaged.map {
            .init(time: $0.time, headDrop: $0.head.map { $0 - raised }, shoulderTilt: $0.tilt - tilt, lean: $0.lean - lean)
        }
        report.moments = PostureReport.Kind.allCases.flatMap { kind in moments(kind, in: report.points) }
            .sorted { ($0.start, $0.kind.rawValue) < ($1.start, $1.kind.rawValue) }
        return report
    }

    private func moments(_ kind: PostureReport.Kind, in points: [PostureReport.Point]) -> [PostureReport.Moment] {
        func applies(_ p: PostureReport.Point) -> Bool {
            switch kind {
            case .headLowered: return (p.headDrop ?? 0) > headLimit
            case .rightShoulderHigher: return p.shoulderTilt > angleLimit
            case .leftShoulderHigher: return p.shoulderTilt < -angleLimit
            case .leanLeft: return p.lean > angleLimit
            case .leanRight: return p.lean < -angleLimit
            }
        }
        return Spans.find(points.filter(applies).map(\.time), step: step, joining: 0.5, shortest: shortestMoment)
            .map { .init(kind: kind, start: $0.lowerBound, end: $0.upperBound) }
    }

    private func reading(_ frame: FrameSample, in track: MotionTrack) -> Reading? {
        guard let body = frame.body else { return nil }
        func place(_ p: TrackedPoint?) -> SIMD2<Double>? {
            guard let p, p.confidence >= minimumConfidence else { return nil }
            return SIMD2(p.x * track.width, p.y * track.height)
        }
        guard let ls = place(body.leftShoulder), let rs = place(body.rightShoulder),
              let lh = place(body.leftHip), let rh = place(body.rightHip) else { return nil }
        let unit = track.shoulderWidth
        let across = ls - rs, up = (ls + rs) / 2 - (lh + rh) / 2
        // Turned well away from the camera, the shoulder line means nothing.
        guard across.x > unit * 0.5, up.y < 0 else { return nil }
        var head: Double?
        let ears = [place(body.leftEar), place(body.rightEar)].compactMap { $0?.y }
        if let nose = place(body.nose), !ears.isEmpty {
            head = (nose.y - ears.reduce(0, +) / Double(ears.count)) / unit
        }
        return Reading(time: frame.time, head: head, tilt: atan2(across.y, across.x) * 180 / .pi, lean: atan2(up.x, -up.y) * 180 / .pi)
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }
}

/// Joins evenly spaced times into stretches.
enum Spans {
    static func find(_ times: [Double], step: Double, joining gap: Double, shortest: Double) -> [ClosedRange<Double>] {
        var found: [ClosedRange<Double>] = []
        for time in times {
            let low = time - step / 2, high = time + step / 2
            if let last = found.last, low - last.upperBound <= gap + 1e-9 {
                found[found.count - 1] = last.lowerBound...high
            } else {
                found.append(low...high)
            }
        }
        return found.filter { $0.upperBound - $0.lowerBound >= shortest - 1e-9 }
    }
}
