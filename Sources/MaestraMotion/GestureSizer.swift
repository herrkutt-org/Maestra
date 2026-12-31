import Foundation

/// How much space the gestures took up, in shoulder widths. Movement towards the camera can't be seen.
public struct GestureSize: Sendable {
    public struct Point: Sendable {
        public var time: Double
        public var width: Double
        public var height: Double
        /// Corner to corner.
        public var size: Double { (width * width + height * height).squareRoot() }
    }

    public struct Moment: Equatable, Sendable {
        public var isLarger: Bool
        public var start: Double
        public var end: Double
        /// Average size compared with the usual size: 1.5 is half as large again.
        public var ratio: Double
    }

    /// Unbroken stretches, so a chart never draws across time that wasn't tracked.
    public var dominant: [[Point]] = []
    public var nonDominant: [[Point]] = []
    /// Stretches where the dominant hand's gesture was clearly larger or smaller than usual.
    public var moments: [Moment] = []
    /// The dominant hand's middle values. Nil if there was too little to measure.
    public var usual: Point?
    /// The dominant hand's smallest and largest sizes, leaving out the most extreme twentieth at each end.
    public var range: ClosedRange<Double>?
    /// Seconds of movement each point covers.
    public var window = 0.0
}

public struct GestureSizer: Sendable {
    var step = 0.25
    var largerThan = 1.3, smallerThan = 0.7
    var shortestMoment = 2.0
    var minimumDuration = 5.0

    public init() {}

    /// With a tempo, each point covers about four beats, so the parts of one pattern aren't mistaken for changes of size.
    public func analyse(_ track: MotionTrack, dominant: Side, tempo: Double?) -> GestureSize {
        var result = GestureSize()
        result.window = tempo.map { min(max(240 / $0, 2), 5) } ?? 3
        result.dominant = measure(track.trajectory(dominant), of: track, window: result.window)
        result.nonDominant = measure(track.trajectory(dominant.opposite), of: track, window: result.window)
        let points = Array(result.dominant.joined())
        guard Double(points.count) * step >= minimumDuration else { return result }
        let usual = PostureAnalyser.median(points.map(\.size))
        guard usual > 0 else { return result }
        result.usual = .init(time: 0, width: PostureAnalyser.median(points.map(\.width)), height: PostureAnalyser.median(points.map(\.height)))
        let sizes = points.map(\.size).sorted()
        result.range = sizes[sizes.count / 20]...sizes[sizes.count - 1 - sizes.count / 20]
        for isLarger in [true, false] {
            let times = points.filter { isLarger ? $0.size > usual * largerThan : $0.size < usual * smallerThan }.map(\.time)
            for span in Spans.find(times, step: step, joining: 0.5, shortest: shortestMoment) {
                let inside = points.filter { span.contains($0.time) }.map(\.size)
                result.moments.append(.init(isLarger: isLarger, start: span.lowerBound, end: span.upperBound,
                                            ratio: inside.reduce(0, +) / Double(inside.count) / usual))
            }
        }
        result.moments.sort { $0.start < $1.start }
        return result
    }

    private func measure(_ hand: HandTrajectory, of track: MotionTrack, window: Double) -> [[GestureSize.Point]] {
        let points = Array(hand.segments.joined())
        guard let first = track.frames.first?.time, let last = track.frames.last?.time, track.frames.count > 1 else { return [] }
        let spacing = (last - first) / Double(track.frames.count - 1)
        let expected = window / spacing
        var parts: [[GestureSize.Point]] = [], current: [GestureSize.Point] = []
        var low = 0
        var time = first + window / 2
        while time <= last - window / 2 + 1e-9 {
            while low < points.count, points[low].time < time - window / 2 { low += 1 }
            let near = points[low...].prefix { $0.time <= time + window / 2 }
            if Double(near.count) >= expected * 0.8 {
                current.append(.init(time: time, width: reach(near.map(\.x)) * track.width / track.shoulderWidth,
                                     height: reach(near.map(\.y)) * track.height / track.shoulderWidth))
            } else if !current.isEmpty {
                parts.append(current)
                current = []
            }
            time += step
        }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    /// Distance covered, ignoring the most extreme fiftieth at each end in case of a stray detection.
    private func reach(_ values: [Double]) -> Double {
        let sorted = values.sorted(), skip = sorted.count / 50
        return sorted[sorted.count - 1 - skip] - sorted[skip]
    }
}
