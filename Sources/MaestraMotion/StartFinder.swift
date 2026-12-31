import Foundation

/// Finds first beats that follow a clear stillness of the hand: the opening, and restarts after a pause or a hold.
/// A video that begins with conducting already under way has no visible start, and none is guessed.
public struct StartFinder: Sendable {
    /// The hand must stay within this many shoulder widths, for at least this many seconds.
    var stillness = 0.12, minimumStill = 0.8
    /// A beat later than this after the hand moves off isn't counted as the one being prepared.
    var longestPreparation = 3.0

    public init() {}

    /// Times of the first beat after each stillness.
    public func starts(in track: MotionTrack, hand: Side, beats: [Beat]) -> [Double] {
        let unit = track.shoulderWidth
        var found: [Double] = []
        for segment in track.trajectory(hand).segments {
            let points = segment.map { (time: $0.time, x: $0.x * track.width / unit, y: $0.y * track.height / unit) }
            var i = 0
            while i < points.count {
                var low = (x: points[i].x, y: points[i].y), high = low
                var j = i
                while j + 1 < points.count {
                    let next = points[j + 1]
                    let left = min(low.x, next.x), right = max(high.x, next.x), top = min(low.y, next.y), bottom = max(high.y, next.y)
                    if hypot(right - left, bottom - top) > stillness { break }
                    low = (left, top)
                    high = (right, bottom)
                    j += 1
                }
                guard points[j].time - points[i].time >= minimumStill else { i += 1; continue }
                let moved = points[j].time
                if let last = points.last?.time,
                   let beat = beats.first(where: { $0.time > moved + 0.1 && $0.time <= min(last, moved + longestPreparation) }),
                   found.last != beat.time {
                    found.append(beat.time)
                }
                i = j + 1
            }
        }
        return found
    }
}
