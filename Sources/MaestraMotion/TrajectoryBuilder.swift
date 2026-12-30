import Foundation

public struct TrajectorySettings: Sendable {
    /// Detections below this Vision confidence are treated as missing.
    public var minimumConfidence = 0.3
    /// A longer gap breaks the line instead of drawing through it.
    public var maximumGap = 0.12
    /// Faster than this (shoulder widths per second) is treated as a tracking error.
    public var maximumSpeed = 25.0
    /// Shorter fragments are discarded as noise.
    public var minimumSegmentLength = 3
    /// Half-width of the smoothing window, in seconds. Centred, so beats are not delayed.
    public var smoothingHalfWindow = 0.07

    public init() {}
}

/// Turns raw detections into drawable paths. Never invents positions across gaps.
public struct TrajectoryBuilder {
    let width: Double
    let height: Double
    let settings: TrajectorySettings

    public init(width: Double, height: Double, settings: TrajectorySettings = .init()) {
        self.width = width
        self.height = height
        self.settings = settings
    }

    public func build(_ side: Side, from frames: [FrameSample]) -> HandTrajectory {
        let widths = frames.compactMap(\.shoulderWidth).sorted()
        // The clip's median, so one bad shoulder reading cannot distort the limit.
        let unit = widths.isEmpty ? height * 0.2 : widths[widths.count / 2]

        var segments: [[TrajectoryPoint]] = []
        var current: [TrajectoryPoint] = []
        for frame in frames {
            guard let wrist = frame.wrist(side), wrist.confidence >= settings.minimumConfidence else { continue }
            let point = TrajectoryPoint(time: frame.time, x: wrist.x, y: wrist.y)
            if let last = current.last {
                let elapsed = point.time - last.time
                let distance = hypot((point.x - last.x) * width, (point.y - last.y) * height)
                let tooFast = distance > settings.maximumSpeed * unit * max(elapsed, 1e-6)
                if elapsed > settings.maximumGap + 1e-9 || tooFast {
                    segments.append(current)
                    current = []
                }
            }
            current.append(point)
        }
        segments.append(current)

        let kept = segments.filter { $0.count >= settings.minimumSegmentLength }
        let used = kept.reduce(0) { $0 + $1.count }
        return HandTrajectory(
            side: side,
            segments: kept.map(smooth),
            coverage: frames.isEmpty ? 0 : Double(used) / Double(frames.count)
        )
    }

    /// Local quadratic fit: removes jitter while preserving the turning points where beats land.
    func smooth(_ points: [TrajectoryPoint]) -> [TrajectoryPoint] {
        points.map { centre in
            let near = points.filter { abs($0.time - centre.time) <= settings.smoothingHalfWindow + 1e-9 }
            guard near.count >= 4 else { return centre }
            let t = near.map { ($0.time - centre.time) / settings.smoothingHalfWindow }
            return TrajectoryPoint(
                time: centre.time,
                x: Self.quadraticValueAtZero(t, near.map(\.x)) ?? centre.x,
                y: Self.quadraticValueAtZero(t, near.map(\.y)) ?? centre.y
            )
        }
    }

    /// Least-squares fit of a + bt + ct², returning a.
    static func quadraticValueAtZero(_ t: [Double], _ v: [Double]) -> Double? {
        var s = [Double](repeating: 0, count: 5)
        var r = [Double](repeating: 0, count: 3)
        for (ti, vi) in zip(t, v) {
            var power = 1.0
            for k in 0..<5 {
                s[k] += power
                if k < 3 { r[k] += power * vi }
                power *= ti
            }
        }
        func det(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double,
                 _ g: Double, _ h: Double, _ i: Double) -> Double {
            a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
        }
        let d = det(s[0], s[1], s[2], s[1], s[2], s[3], s[2], s[3], s[4])
        guard abs(d) > 1e-9 else { return nil }
        return det(r[0], s[1], s[2], r[1], s[2], s[3], r[2], s[3], s[4]) / d
    }
}
