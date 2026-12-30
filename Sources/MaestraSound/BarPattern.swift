import Foundation

/// Where the conducting hand was at one moment. Any unit of length will do, as long as x and y share it.
public struct GesturePoint: Equatable, Sendable {
    public var time: Double
    public var x: Double
    public var y: Double

    public init(time: Double, x: Double, y: Double) {
        self.time = time
        self.x = x
        self.y = y
    }
}

/// Follows how far the repeating shape of a bar runs ahead of or behind a pulse.
///
/// Single beats can be missed, and half a beat early looks like half a beat late. The shape of a whole bar has neither
/// problem: it is recognised from all of its motion, and followed step by step so that it cannot slip by a beat.
struct BarPattern {
    /// Beats in the repeating shape.
    var bar: Int
    /// For each sound: how far the shape is behind it, in beats. Below zero is ahead. Only changes have meaning.
    var shift: [Double]
    /// How alike the bars are, from 0 to 1.
    var likeness: Double
    /// Typical difference, in beats, between timing taken from the sideways and from the up-and-down motion.
    var disagreement: Double

    /// In 60 simulated minutes of meaningless movement, disagreement never came below 0.14. The first real recording gave
    /// 0.03, with a likeness of 0.98. Both checks must pass.
    static let allowedDisagreement = 0.12
    static let requiredLikeness = 0.85
    /// Steps per beat when following. The result is refined between steps afterwards.
    private static let grid = 20
    /// The window for reading the shape is about three bars wide, fading towards its edges.
    private static let spread = 2.5

    /// Position in the path is measured in sounds, so a change of tempo in the sound does not disturb the shape.
    static func find(path: [GesturePoint], times: [Double]) -> BarPattern? {
        // Longest first. A shorter bar has to be clearly better, because two bars of two also repeat every four.
        let candidates = all(path: path, times: times).filter { $0.disagreement <= allowedDisagreement && $0.likeness >= requiredLikeness }
        guard var best = candidates.first else { return nil }
        for other in candidates.dropFirst() where other.likeness > best.likeness + 0.05 { best = other }
        return best
    }

    static func all(path: [GesturePoint], times: [Double]) -> [BarPattern] {
        guard times.count >= 16 else { return [] }
        var points: [(u: Double, x: Double, y: Double)] = [], k = 0
        for point in withoutGlitches(path) where point.time >= times[0] && point.time <= times[times.count - 1] {
            while k < times.count - 2, times[k + 1] < point.time { k += 1 }
            points.append((Double(k) + (point.time - times[k]) / (times[k + 1] - times[k]), point.x, point.y))
        }
        return [4, 3, 2].compactMap { find(points, count: times.count, bar: $0) }
    }

    private static func find(_ list: [(u: Double, x: Double, y: Double)], count: Int, bar: Int) -> BarPattern? {
        let points = Points(list, bar: bar)
        let shapes = (0..<count).map { shape(points, at: Double($0), bar: bar) }
        guard shapes.filter({ $0 != nil }).count >= count * 4 / 5 else { return nil }
        // Learn the typical shape. Several starting points, because the first bars may be unlike the rest.
        var best: Followed?
        for start in stride(from: 2, to: count, by: max(1, count / 5)) {
            guard var typical = shapes[start] else { continue }
            var found = follow(shapes, typical, bar)
            for _ in 0..<3 {
                var sum = [Wave](repeating: Wave(), count: typical.count)
                for (shape, step) in zip(shapes, found.path) {
                    guard let shape else { continue }
                    for h in sum.indices { sum[h] = sum[h] + shape[h].turned(turn(h, -step, bar)) }
                }
                typical = normal(sum)
                found = follow(shapes, typical, bar)
            }
            if found.likeness > best?.likeness ?? 0 { best = found }
        }
        guard let best else { return nil }
        // Follow the sideways and the up-and-down motion separately. In real conducting both tell the same story.
        func alone(_ waves: Range<Int>) -> [Double] {
            var sum = [Wave](repeating: Wave(), count: waves.count)
            let parts = shapes.map { $0.map { normal(Array($0[waves])) } }
            for (part, step) in zip(parts, best.path) {
                guard let part else { continue }
                for h in sum.indices { sum[h] = sum[h] + part[h].turned(turn(h, -step, bar)) }
            }
            return unwrapped(follow(parts, normal(sum), bar), bar)
        }
        let shift = unwrapped(best, bar), across = alone(0..<bar), up = alone(bar..<(2 * bar))
        let apart = zip(across, up).map { $0 - $1 }, usual = ClickDetector.median(apart[...])
        return BarPattern(bar: bar, shift: shift, likeness: best.likeness, disagreement: ClickDetector.median(apart.map { abs($0 - usual) }[...]))
    }

    /// Neighbouring steps are always close, so a jump across the end of the grid is not a real one.
    private static func unwrapped(_ found: Followed, _ bar: Int) -> [Double] {
        let size = bar * grid
        var total = found.path[0], shift = [(Double(total) + found.refined[0]) / Double(grid)]
        for i in 1..<found.path.count {
            var step = found.path[i] - found.path[i - 1]
            if step > size / 2 { step -= size } else if step < -size / 2 { step += size }
            total += step
            shift.append((Double(total) + found.refined[i]) / Double(grid))
        }
        return shift
    }

    // MARK: The shape of a bar

    /// One wave of the shape, as a pair of numbers that turn when the shape is shifted.
    struct Wave {
        var a = 0.0, b = 0.0
        static func + (l: Wave, r: Wave) -> Wave { Wave(a: l.a + r.a, b: l.b + r.b) }
        func turned(_ angle: Double) -> Wave { Wave(a: a * cos(angle) - b * sin(angle), b: a * sin(angle) + b * cos(angle)) }
        func dot(_ other: Wave) -> Double { a * other.a + b * other.b }
    }

    /// Waves for x, then for y: once a bar, twice a bar, up to once a beat.
    private static func turn(_ wave: Int, _ step: Int, _ bar: Int) -> Double {
        2 * .pi * Double(wave % bar + 1) / Double(bar) * Double(step) / Double(grid)
    }

    private static func normal(_ waves: [Wave]) -> [Wave] {
        let size = waves.reduce(0) { $0 + $1.dot($1) }.squareRoot()
        return size > 0 ? waves.map { Wave(a: $0.a / size, b: $0.b / size) } : waves
    }

    /// Least squares over a soft window, which copes with missing frames and with the start and end of the video.
    private static func shape(_ points: Points, at centre: Double, bar: Int) -> [Wave]? {
        let low = points.first(from: centre - 2.4 * spread), high = points.first(from: centre + 2.4 * spread)
        let size = 2 * bar + 1, width = size + 2
        guard high - low >= size * 6 else { return nil }
        var matrix = [Double](repeating: 0, count: size * width)
        for n in low..<high {
            let distance = (points.u[n] - centre) / spread, weight = exp(-distance * distance / 2)
            for i in 0..<size {
                let scaled = weight * points.waves[n * size + i]
                for j in 0..<size { matrix[i * width + j] += scaled * points.waves[n * size + j] }
                matrix[i * width + size] += scaled * points.x[n]
                matrix[i * width + size + 1] += scaled * points.y[n]
            }
        }
        guard solve(&matrix, size) else { return nil }
        var waves: [Wave] = []
        for column in 0..<2 {
            for h in 0..<bar { waves.append(Wave(a: matrix[(1 + 2 * h) * width + size + column], b: matrix[(2 + 2 * h) * width + size + column])) }
        }
        return normal(waves)
    }

    /// Gaussian elimination, leaving the two solutions in the last two columns.
    private static func solve(_ m: inout [Double], _ n: Int) -> Bool {
        let width = n + 2
        for i in 0..<n {
            var pivot = i
            for r in i..<n where abs(m[r * width + i]) > abs(m[pivot * width + i]) { pivot = r }
            let lead = m[pivot * width + i]
            guard abs(lead) > 1e-9 else { return false }
            if pivot != i { for c in 0..<width { m.swapAt(i * width + c, pivot * width + c) } }
            for c in i..<width { m[i * width + c] /= lead }
            for r in 0..<n where r != i {
                let factor = m[r * width + i]
                if factor != 0 { for c in i..<width { m[r * width + c] -= factor * m[i * width + c] } }
            }
        }
        return true
    }

    /// The path, with position measured in sounds and the waves worked out once for every point.
    private struct Points {
        var u: [Double] = [], x: [Double] = [], y: [Double] = [], waves: [Double] = []

        init(_ list: [(u: Double, x: Double, y: Double)], bar: Int) {
            u = list.map(\.u)
            x = list.map(\.x)
            y = list.map(\.y)
            waves.reserveCapacity(u.count * (2 * bar + 1))
            for place in u {
                waves.append(1)
                for h in 1...bar {
                    let angle = 2 * .pi * Double(h) * place / Double(bar)
                    waves.append(cos(angle))
                    waves.append(sin(angle))
                }
            }
        }

        /// Index of the first point at or after a position.
        func first(from position: Double) -> Int {
            var low = 0, high = u.count
            while low < high {
                let middle = (low + high) / 2
                if u[middle] < position { low = middle + 1 } else { high = middle }
            }
            return low
        }
    }

    // MARK: Following it

    private struct Followed {
        var path: [Int]
        /// The best place between steps, from -0.5 to 0.5.
        var refined: [Double]
        var likeness: Double
    }

    /// The smoothest sequence of shifts that fits every bar well.
    private static func follow(_ shapes: [[Wave]?], _ typical: [Wave], _ bar: Int) -> Followed {
        let size = bar * grid, reach = grid / 5
        // A shape running late has been turned forwards. Turning the typical shape to match it costs less than turning each bar.
        let turned = (0..<size).map { step in typical.indices.map { typical[$0].turned(turn($0, step, bar)) } }
        let table = shapes.map { shape -> [Double] in
            guard let shape else { return [Double](repeating: 0, count: size) }
            return turned.map { target in
                var sum = 0.0
                for h in target.indices { sum += target[h].a * shape[h].a + target[h].b * shape[h].b }
                return sum
            }
        }
        var score = table[0], back: [[Int]] = []
        for row in table.dropFirst() {
            var next = [Double](repeating: -.infinity, count: size), from = [Int](repeating: 0, count: size)
            for s in 0..<size {
                for move in -reach...reach {
                    let previous = (s - move + size) % size, speed = Double(move) / Double(grid)
                    let value = score[previous] - 4 * speed * speed
                    if value > next[s] { next[s] = value; from[s] = previous }
                }
                next[s] += row[s]
            }
            score = next
            back.append(from)
        }
        var path = [score.indices.max { score[$0] < score[$1] }!]
        for from in back.reversed() { path.append(from[path.last!]) }
        path.reverse()
        let heard = shapes.indices.filter { shapes[$0] != nil }
        let refined = path.indices.map { i -> Double in
            let row = table[i], here = row[path[i]], left = row[(path[i] + size - 1) % size], right = row[(path[i] + 1) % size]
            let bend = left - 2 * here + right
            return bend < -1e-9 ? max(-0.5, min(0.5, (left - right) / (2 * bend))) : 0
        }
        return Followed(path: path, refined: refined, likeness: ClickDetector.median(heard.map { table[$0][path[$0]] }[...]))
    }

    /// Replaces each position with the middle of five, which removes jumps of one or two frames.
    private static func withoutGlitches(_ path: [GesturePoint]) -> [GesturePoint] {
        path.indices.map { i in
            let near = path[max(0, i - 2)...min(path.count - 1, i + 2)]
            return GesturePoint(time: path[i].time, x: ClickDetector.median(near.map(\.x)[...]), y: ClickDetector.median(near.map(\.y)[...]))
        }
    }
}
