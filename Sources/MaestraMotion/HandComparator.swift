import Foundation

/// How the non-dominant hand relates to the dominant hand over time. An observation, not a judgement:
/// mirroring is often a deliberate choice.
public struct HandRelationship: Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        /// Moving as a mirror image of the dominant hand.
        case mirroring
        /// Moving, but not mirroring.
        case independent
        /// Staying in roughly the same place.
        case resting
    }

    public struct Span: Equatable, Sendable {
        public var start: Double
        public var end: Double
        public var kind: Kind
        public var duration: Double { end - start }
    }

    /// In time order. Time in which either hand was not tracked is left out.
    public var spans: [Span]

    public var measuredDuration: Double { spans.reduce(0) { $0 + $1.duration } }

    /// Share of the measured time, 0...1.
    public func fraction(_ kind: Kind) -> Double {
        let total = measuredDuration
        return total > 0 ? spans.filter { $0.kind == kind }.reduce(0) { $0 + $1.duration } / total : 0
    }
}

public struct HandComparator {
    /// Length of movement compared at a time, in seconds.
    public var window = 1.5
    /// Travel within a window, in shoulder widths, below which a hand counts as resting. Travel is used rather than
    /// speed so that a slow, sustained gesture is not mistaken for rest.
    public var restingTravel = 0.3
    /// Similarity (-1...1) of the mirrored movements from which they count as mirroring.
    public var mirroringSimilarity = 0.6
    /// One hand may lead the other by this much and still be mirroring.
    public var maximumLag = 0.1
    /// Shorter changes are absorbed into the span before them.
    public var minimumSpan = 1.0

    private let step = 0.25

    public init() {}

    struct Moment {
        var time: Double
        var lead: SIMD2<Double>   // dominant hand, in shoulder widths
        var other: SIMD2<Double>
    }

    public func analyse(_ track: MotionTrack, dominant: Side) -> HandRelationship {
        var spans: [HandRelationship.Span] = []
        for run in sharedRuns(track, dominant) { spans += analyse(run) }
        return HandRelationship(spans: spans)
    }

    /// Stretches in which both hands were tracked without a break.
    private func sharedRuns(_ track: MotionTrack, _ dominant: Side) -> [[Moment]] {
        let scale = SIMD2(track.width, track.height) / track.shoulderWidth
        var runs: [[Moment]] = []
        for lead in track.trajectory(dominant).segments {
            for other in track.trajectory(dominant.opposite).segments {
                let places = Dictionary(other.map { ($0.time, $0) }, uniquingKeysWith: { first, _ in first })
                let run = lead.compactMap { p in
                    places[p.time].map { Moment(time: p.time, lead: SIMD2(p.x, p.y) * scale, other: SIMD2($0.x, $0.y) * scale) }
                }
                if let first = run.first, let last = run.last, last.time - first.time >= window { runs.append(run) }
            }
        }
        return runs.sorted { $0[0].time < $1[0].time }
    }

    private func analyse(_ run: [Moment]) -> [HandRelationship.Span] {
        let start = run[0].time, end = run[run.count - 1].time
        var spans: [HandRelationship.Span] = []
        for time in stride(from: start, to: end, by: step) {
            // Near the ends the window slides inward rather than shrinking.
            let from = min(max(time + step / 2 - window / 2, start), end - window)
            let kind = classify(run, from: from, to: from + window)
            let stop = min(time + step, end)
            if let last = spans.last, last.kind == kind {
                spans[spans.count - 1].end = stop
            } else {
                spans.append(.init(start: time, end: stop, kind: kind))
            }
        }
        return absorbShortSpans(spans)
    }

    func classify(_ run: [Moment], from: Double, to: Double) -> HandRelationship.Kind {
        guard let first = run.firstIndex(where: { $0.time >= from - 1e-9 }),
              let last = run.lastIndex(where: { $0.time <= to + 1e-9 }), last - first >= 4 else { return .resting }
        let part = run[first...last]
        guard Self.travel(part.map(\.other)) >= restingTravel else { return .resting }
        guard Self.travel(part.map(\.lead)) >= restingTravel else { return .independent }
        let frame = (part[last].time - part[first].time) / Double(last - first)
        let lag = Int((maximumLag / frame).rounded())
        let best = (-lag...lag).map { similarity(run, first, last, lag: $0) }.max() ?? 0
        return best >= mirroringSimilarity ? .mirroring : .independent
    }

    /// Diagonal of the box containing the movement.
    static func travel(_ points: [SIMD2<Double>]) -> Double {
        guard var low = points.first else { return 0 }
        var high = low
        for p in points {
            low = SIMD2(min(low.x, p.x), min(low.y, p.y))
            high = SIMD2(max(high.x, p.x), max(high.y, p.y))
        }
        return hypot(high.x - low.x, high.y - low.y)
    }

    /// Compares velocities, with one hand flipped left to right: 1 is a perfect mirror image.
    private func similarity(_ run: [Moment], _ first: Int, _ last: Int, lag: Int) -> Double {
        var product = 0.0, leadSize = 0.0, otherSize = 0.0
        for i in first..<last where i + lag >= 0 && i + lag + 1 < run.count {
            let a = (run[i + lag + 1].lead - run[i + lag].lead) / (run[i + lag + 1].time - run[i + lag].time)
            let b = (run[i + 1].other - run[i].other) / (run[i + 1].time - run[i].time)
            product += a.y * b.y - a.x * b.x
            leadSize += a.x * a.x + a.y * a.y
            otherSize += b.x * b.x + b.y * b.y
        }
        let size = (leadSize * otherSize).squareRoot()
        return size > 1e-9 ? product / size : 0
    }

    private func absorbShortSpans(_ spans: [HandRelationship.Span]) -> [HandRelationship.Span] {
        var result: [HandRelationship.Span] = []
        for span in spans {
            if let last = result.last, last.kind == span.kind || span.duration < minimumSpan {
                result[result.count - 1].end = span.end
            } else if let last = result.last, result.count == 1, last.duration < minimumSpan {
                // A brief opening span has nothing before it, so it joins the one after.
                result[0] = .init(start: last.start, end: span.end, kind: span.kind)
            } else {
                result.append(span)
            }
        }
        return result
    }
}
