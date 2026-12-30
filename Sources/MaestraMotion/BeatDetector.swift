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
    /// The smaller fall and rise accepted where a beat seems to be missing.
    public var shallowDepth = 0.04
    /// Beats closer together than this are treated as one (0.25 s is 240 beats per minute).
    public var minimumSpacing = 0.25
    /// Fewer intervals than this are not enough to state a tempo.
    public var minimumIntervals = 6

    public init() {}

    public func analyse(_ track: MotionTrack, hand side: Side) -> BeatAnalysis {
        let unit = track.shoulderWidth
        let turns = track.trajectory(side).segments.map { self.turns(in: $0, height: track.height, unit: unit) }
        var runs = turns.map(clearBeats)
        // Never measure an interval across a break in tracking.
        func intervals() -> [Double] { runs.flatMap { run in zip(run, run.dropFirst()).map { $1.beat.time - $0.beat.time } } }

        let clear = intervals()
        guard clear.count >= minimumIntervals else { return result(runs, tempo: nil, variation: nil) }
        runs = zip(runs, turns).map { fillGaps($0, from: $1, typical: Self.median(clear)) }

        let all = intervals(), typical = Self.median(all)
        let differences = all.map { abs($0 - typical) / typical }
        let regular = Double(differences.filter { $0 <= 0.2 }.count) / Double(all.count)
        guard regular >= 0.6 else { return result(runs, tempo: nil, variation: nil) }
        // Average over the whole clip, counting a double-length gap as two beats. Low points fall slightly early or
        // late depending on the beat of the bar, which would bias a tempo taken from the median gap alone.
        let usable = all.filter { $0 <= typical * 2.5 }
        let count = usable.reduce(0.0) { $0 + ($1 >= typical * Self.doubleGap ? 2 : 1) }
        return result(runs, tempo: 60 * count / usable.reduce(0, +), variation: Self.median(differences))
    }

    /// From this many typical gaps, a gap counts as two beats. Single long beats of about 1.5 are common.
    private static let doubleGap = 1.7

    private struct Turn {
        var beat: Beat
        var prominence: Double
    }

    private func result(_ runs: [[Turn]], tempo: Double?, variation: Double?) -> BeatAnalysis {
        BeatAnalysis(beats: runs.flatMap { $0.map(\.beat) }, tempo: tempo, variation: variation)
    }

    private func clearBeats(_ turns: [Turn]) -> [Turn] {
        var kept: [Turn] = []
        for turn in turns.sorted(by: { $0.prominence > $1.prominence })
        where turn.prominence >= minimumDepth
            && kept.allSatisfy({ abs($0.beat.time - turn.beat.time) >= minimumSpacing }) {
            kept.append(turn)
        }
        return kept.sorted { $0.beat.time < $1.beat.time }
    }

    /// Accepts a shallower turn only near the middle of a double-length gap, where a beat is expected.
    private func fillGaps(_ beats: [Turn], from turns: [Turn], typical: Double) -> [Turn] {
        var filled = beats
        for (a, b) in zip(beats, beats.dropFirst()) {
            let gap = b.beat.time - a.beat.time
            guard gap >= typical * Self.doubleGap, gap <= typical * 2.5 else { continue }
            let middle = turns.filter { abs($0.beat.time - a.beat.time - gap / 2) <= gap * 0.15 }
            if let best = middle.max(by: { $0.prominence < $1.prominence }) { filled.append(best) }
        }
        return filled.sorted { $0.beat.time < $1.beat.time }
    }

    /// Every low turning point, including ones too shallow to be a beat without other evidence.
    private func turns(in path: [TrajectoryPoint], height: Double, unit: Double) -> [Turn] {
        guard path.count >= 3 else { return [] }
        let depth = path.map { $0.y * height / unit } // larger means lower in the picture
        var turns: [Turn] = []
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
            if prominence >= shallowDepth {
                turns.append(Turn(beat: Beat(time: Self.turningTime(path, depth, i), x: path[i].x, y: path[i].y), prominence: prominence))
            }
        }
        return turns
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
