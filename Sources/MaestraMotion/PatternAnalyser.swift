import Foundation

/// How the dominant hand drew the beat pattern. Lengths are in shoulder widths. Only the wrist is measured, not the baton.
public struct BeatPattern: Sendable {
    public struct Level: Equatable, Sendable {
        public var time: Double
        /// Above (positive) or below the usual beat height.
        public var offset: Double
    }

    public struct Moment: Equatable, Sendable {
        public var start: Double
        public var end: Double
    }

    /// One real bar, in shoulder widths with down positive, as the camera saw it.
    public struct Example: Sendable {
        public var path: [TrajectoryPoint]
        public var beats: [TrajectoryPoint]
        public var start: Double { path.first?.time ?? 0 }
    }

    /// Where each beat landed compared with the usual height.
    public var levels: [Level] = []
    /// How far below the shoulders beats usually landed. Nil if the shoulders weren't tracked.
    public var belowShoulders: Double?
    /// The height covered by the middle half of the beats: small means they landed on one level.
    public var spread: Double?
    /// How far the hand usually rose after a beat, before the middle of the next one, and the middle half of those rises.
    public var rebound: Double?
    public var reboundRange: ClosedRange<Double>?
    /// Shoulder widths a second: on average, and reached only in the fastest twentieth of the time.
    public var averageSpeed: Double?
    public var fastSpeed: Double?
    /// After how many beats the movement repeated itself. Nil if no repeat was clear.
    public var beatsPerBar: Int?
    /// How far apart the hand usually was at the same point of neighbouring bars.
    public var barDifference: Double?
    /// Passages where neighbouring bars differed much more than usual.
    public var changes: [Moment] = []

    /// The bar most like the one after it, out of those with every beat found if there are any. Nil if no repeat was clear.
    public var example: Example?

    public var isEmpty: Bool { levels.isEmpty }
}

public struct PatternAnalyser: Sendable {
    var minimumBeats = 8
    /// A repeat counts only when neighbouring bars are this much closer than bars compared half a beat out of step.
    var clearRepeat = 0.65
    var changedMoreThan = 1.8
    var shortestChange = 2.0
    private let step = 0.04

    public init() {}

    public func analyse(_ track: MotionTrack, hand: Side, beats analysis: BeatAnalysis) -> BeatPattern {
        var result = BeatPattern()
        let unit = track.shoulderWidth
        // Up is positive.
        let segments = track.trajectory(hand).segments.map { segment in
            segment.map { Place(time: $0.time, x: $0.x * track.width / unit, y: -$0.y * track.height / unit) }
        }
        let beats = analysis.beats.map { Place(time: $0.time, x: $0.x * track.width / unit, y: -$0.y * track.height / unit) }
        guard beats.count >= minimumBeats else { return result }

        let usual = BeatDetector.median(beats.map(\.y))
        result.levels = beats.map { .init(time: $0.time, offset: $0.y - usual) }
        result.spread = Self.share(0.75, of: beats.map(\.y)) - Self.share(0.25, of: beats.map(\.y))
        let shoulders = track.frames.compactMap { frame -> Double? in
            guard let left = frame.body?.leftShoulder, let right = frame.body?.rightShoulder else { return nil }
            return -(left.y + right.y) / 2 * track.height / unit
        }
        if shoulders.count * 2 > track.frames.count { result.belowShoulders = BeatDetector.median(shoulders) - usual }

        measureRebound(beats, segments, &result)
        measureSpeed(segments, &result)
        if let tempo = analysis.tempo { measureRepeat(segments, beats, beat: 60 / tempo, &result) }
        return result
    }

    private struct Place {
        var time: Double
        var x: Double
        var y: Double
    }

    private static func share(_ part: Double, of values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[Int((part * Double(sorted.count - 1)).rounded())]
    }

    private func measureRebound(_ beats: [Place], _ segments: [[Place]], _ result: inout BeatPattern) {
        let typical = BeatDetector.median(zip(beats, beats.dropFirst()).map { $1.time - $0.time })
        var rises: [Double] = []
        for (beat, next) in zip(beats, beats.dropFirst()) where next.time - beat.time <= typical * 1.5 {
            // Not measured across a break in tracking.
            guard let segment = segments.first(where: { $0.first!.time <= beat.time && $0.last!.time >= next.time }) else { continue }
            let middle = (beat.time + next.time) / 2
            let high = segment.lazy.filter { $0.time >= beat.time && $0.time <= middle }.map(\.y).max()
            if let high { rises.append(max(0, high - beat.y)) }
        }
        guard rises.count >= minimumBeats - 1 else { return }
        result.rebound = BeatDetector.median(rises)
        result.reboundRange = Self.share(0.25, of: rises)...Self.share(0.75, of: rises)
    }

    private func measureSpeed(_ segments: [[Place]], _ result: inout BeatPattern) {
        // Over about a tenth of a second, so results at 30 and 60 frames a second can be compared.
        var speeds: [Double] = []
        for segment in segments {
            var j = 0
            for place in segment {
                while j < segment.count, segment[j].time < place.time + 0.095 { j += 1 }
                guard j < segment.count else { break }
                speeds.append(hypot(segment[j].x - place.x, segment[j].y - place.y) / (segment[j].time - place.time))
            }
        }
        guard speeds.count >= 60 else { return }
        result.averageSpeed = speeds.reduce(0, +) / Double(speeds.count)
        result.fastSpeed = Self.share(0.95, of: speeds)
    }

    /// Lays the movement over itself a number of beats later. The shortest number that fits well is the bar.
    private func measureRepeat(_ segments: [[Place]], _ beats: [Place], beat: Double, _ result: inout BeatPattern) {
        let grid = resample(segments)
        func typical(_ beats: Double) -> Double? {
            let values = differences(grid, lag: beats * beat).map(\.value)
            return Double(values.count) * 0.25 >= 8 ? BeatDetector.median(values) : nil
        }
        let outOfStep = [1.5, 2.5, 3.5, 4.5].compactMap(typical)
        guard !outOfStep.isEmpty else { return }
        let background = BeatDetector.median(outOfStep)
        let candidates = (1...6).compactMap { count in typical(Double(count)).map { (count: count, value: $0) } }
        guard let closest = candidates.map(\.value).min(), closest > 0, closest <= background * clearRepeat,
              let bar = candidates.first(where: { $0.value <= closest * 1.2 }) else { return }
        result.beatsPerBar = bar.count
        result.barDifference = bar.value
        let points = differences(grid, lag: Double(bar.count) * beat)
        let changed = points.filter { $0.value > max(bar.value * changedMoreThan, bar.value + 0.1) }.map(\.time)
        result.changes = Spans.find(changed, step: 0.25, joining: 0.5, shortest: shortestChange).map { .init(start: $0.lowerBound, end: $0.upperBound) }
        let length = Double(bar.count) * beat
        // Preferably a bar in which every beat was found, since sideways beats can be missed.
        let whole = points.filter { point in
            beats.filter { $0.time >= point.time - length && $0.time <= point.time }.count == bar.count
        }
        if let steadiest = (whole.isEmpty ? points : whole).min(by: { $0.value < $1.value }) {
            let end = steadiest.time
            func inside(_ places: [Place]) -> [TrajectoryPoint] {
                places.filter { $0.time >= end - length && $0.time <= end }.map { .init(time: $0.time, x: $0.x, y: -$0.y) }
            }
            // The segment holding most of the bar, so the line never crosses a break in tracking.
            if let path = segments.map(inside).max(by: { $0.count < $1.count }), path.count > 2 {
                result.example = .init(path: path, beats: inside(beats))
            }
        }
    }

    private func resample(_ segments: [[Place]]) -> [Place?] {
        guard let end = segments.last?.last?.time else { return [] }
        var grid = [Place?](repeating: nil, count: Int(end / step) + 1)
        for segment in segments {
            var j = 0
            for index in Int((segment[0].time / step).rounded(.up))..<grid.count {
                let time = Double(index) * step
                while j + 1 < segment.count, segment[j + 1].time < time { j += 1 }
                guard j + 1 < segment.count else { break }
                let a = segment[j], b = segment[j + 1], part = (time - a.time) / (b.time - a.time)
                grid[index] = Place(time: time, x: a.x + part * (b.x - a.x), y: a.y + part * (b.y - a.y))
            }
        }
        return grid
    }

    /// The typical distance, over one lag, between the hand and where it was a lag later. The lag may stretch by a tenth,
    /// so a small change of speed isn't read as a different pattern.
    private func differences(_ grid: [Place?], lag: Double) -> [(time: Double, value: Double)] {
        let length = Int((lag / step).rounded()), window = length
        let stretches = Int((Double(length) * 0.1).rounded())
        guard length > 0 else { return [] }
        var found: [(time: Double, value: Double)] = []
        var time = 0.0
        while Int(time / step) + window + length + stretches < grid.count {
            let start = Int(time / step)
            var best: Double?
            for shift in stride(from: length - stretches, through: length + stretches, by: 1) {
                var total = 0.0, count = 0
                for i in stride(from: start, to: start + window, by: 2) {
                    guard let a = grid[i], let b = grid[i + shift] else { continue }
                    total += hypot(a.x - b.x, a.y - b.y)
                    count += 1
                }
                if count * 2 >= Int(Double(window) * 0.8) { best = min(best ?? .infinity, total / Double(count)) }
            }
            // Named by the boundary between the two bars.
            if let best { found.append((time + lag, best)) }
            time += 0.25
        }
        return found
    }
}
