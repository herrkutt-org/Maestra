import Foundation

/// An estimated ictus: where the hand turned at the bottom of a gesture.
public struct Beat: Equatable, Sendable {
    public var time: Double
    public var x: Double
    public var y: Double
}

public struct BeatAnalysis: Sendable {
    public var beats: [Beat]
    /// Beats per minute, or nil when the spacing is too irregular, or there are too few beats, to name one.
    public var tempo: Double?
    /// Typical difference between one beat's length and the overall tempo, as a fraction (0.05 = 5%).
    public var variation: Double?
}

/// Estimates beats from the low turning points of one hand.
/// It cannot tell a beat from a deep rebound, and may miss beats in very smooth, level gestures.
public struct BeatDetector {
    /// How far the hand must fall and then rise, in shoulder widths, for a turn to count.
    public var minimumDepth = 0.1
    /// Beats closer together than this are treated as one (0.25 s is 240 beats per minute).
    public var minimumSpacing = 0.25
    /// Fewer intervals than this are not enough to state a tempo.
    public var minimumIntervals = 6

    public init() {}

    public func analyse(_ track: MotionTrack, hand side: Side) -> BeatAnalysis {
        let unit = track.shoulderWidth
        var beats: [Beat] = []
        var intervals: [Double] = []
        for segment in track.trajectory(side).segments {
            let found = self.beats(in: segment, height: track.height, unit: unit)
            // Never measure an interval across a break in tracking.
            intervals += zip(found, found.dropFirst()).map { $1.time - $0.time }
            beats += found
        }
        guard intervals.count >= minimumIntervals else { return BeatAnalysis(beats: beats, tempo: nil, variation: nil) }
        let typical = Self.median(intervals)
        let differences = intervals.map { abs($0 - typical) / typical }
        let regular = Double(differences.filter { $0 <= 0.2 }.count) / Double(intervals.count)
        guard regular >= 0.6 else { return BeatAnalysis(beats: beats, tempo: nil, variation: nil) }
        // Average over the whole clip, counting a double-length gap as two beats. Low points fall slightly early or
        // late depending on the beat of the bar, which would bias a tempo taken from the median gap alone.
        let usable = intervals.filter { $0 <= typical * 2.5 }
        let count = usable.reduce(0) { $0 + max(1, ($1 / typical).rounded()) }
        return BeatAnalysis(beats: beats, tempo: 60 * count / usable.reduce(0, +), variation: Self.median(differences))
    }

    private func beats(in path: [TrajectoryPoint], height: Double, unit: Double) -> [Beat] {
        guard path.count >= 3 else { return [] }
        let depth = path.map { $0.y * height / unit } // larger means lower in the picture
        var candidates: [(index: Int, prominence: Double)] = []
        for i in 1..<(path.count - 1) where depth[i] > depth[i - 1] && depth[i] >= depth[i + 1] {
            // Rise on each side before the hand next goes lower than this point.
            func rise<S: Sequence>(_ indices: S) -> Double where S.Element == Int {
                var highest = depth[i]
                for j in indices {
                    if depth[j] > depth[i] { break }
                    highest = min(highest, depth[j])
                }
                return depth[i] - highest
            }
            let prominence = min(rise((0..<i).reversed()), rise((i + 1)..<path.count))
            if prominence >= minimumDepth { candidates.append((i, prominence)) }
        }
        var kept: [Int] = []
        for candidate in candidates.sorted(by: { $0.prominence > $1.prominence })
        where kept.allSatisfy({ abs(path[$0].time - path[candidate.index].time) >= minimumSpacing }) {
            kept.append(candidate.index)
        }
        return kept.sorted().map { i in
            Beat(time: Self.turningTime(path, depth, i), x: path[i].x, y: path[i].y)
        }
    }

    /// Fits a parabola through three points, so timing is finer than one video frame.
    private static func turningTime(_ path: [TrajectoryPoint], _ v: [Double], _ i: Int) -> Double {
        let a = path[i - 1].time - path[i].time, b = path[i + 1].time - path[i].time
        let p = v[i - 1] - v[i], q = v[i + 1] - v[i]
        let curve = (p / a - q / b) / (a - b)
        guard curve < 0 else { return path[i].time }
        let slope = p / a - curve * a
        return path[i].time + min(max(-slope / (2 * curve), a), b)
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted(), n = sorted.count
        return n % 2 == 1 ? sorted[n / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2
    }
}
