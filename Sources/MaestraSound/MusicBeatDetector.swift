import Foundation

/// Finds the beat of recorded music, following tempo changes. Stretches where the beat is not clear are left out.
///
/// The beat is worked out four times: from all pitches together, and from low, middle and high pitches alone. Where those
/// don't agree, there is no beat that Maestra can be sure of.
public struct MusicBeatDetector {
    /// How strongly new sounds started, 100 times a second, in low, middle and high pitches. Too coarse to hold any words or
    /// melody.
    public struct Strength: Codable, Equatable, Sendable {
        public var start: Double
        public var rate: Double
        public var bands: [[Float]]
    }

    /// 40 to 208 beats a minute.
    static let slowest = 1.5, fastest = 60.0 / 208
    /// A beat only counts as heard in a band if it is within this share of a beat.
    static let tolerance = 0.13

    var threshold: Float = 0.9
    var stiffness: Float = 60
    var priorWeight: Float = 2
    var needed = 0.9
    var minimumBeats = 16
    /// In seconds, and as a share of a beat.
    var maximumUnevenness = (time: 0.045, share: 0.1)
    /// This share of nearby beats must have a clear new sound on them.
    var minimumPresence = 0.7

    public init() {}

    public func strength(of url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> Strength {
        Self.strength(try await SoundEnvelope.read(url, progress: progress))
    }

    static func strength(_ envelope: SoundEnvelope) -> Strength {
        // Two steps of about 5 ms are joined. Each compares with 20 ms before, so the rise is centred 10 ms earlier.
        let bands = envelope.bands.map { band in stride(from: 0, to: band.count - 1, by: 2).map { band[$0] + band[$0 + 1] } }
        return Strength(start: envelope.time(ofOnset: 0.5) - 0.01, rate: SoundEnvelope.sampleRate / Double(2 * SoundEnvelope.hop), bands: bands)
    }

    /// Each run is a stretch where the beat was clear.
    public func runs(in strength: Strength) -> [PulseRun] { trace(strength).runs }

    struct Trace {
        var beats: [Double] = []
        /// From 0 to 1, how far the separate pitches agree around each beat.
        var agreement: [Double] = []
        /// How much the length of a beat jumps from one to the next around each beat, as a share of the beat.
        var unevenness: [Double] = []
        var presence: [Double] = []
        var runs: [PulseRun] = []
    }

    func trace(_ strength: Strength) -> Trace {
        guard strength.bands.count == 3, let count = strength.bands.map(\.count).min(), Double(count) > 5 * strength.rate else { return Trace() }
        let bands = strength.bands.map { Self.evened($0, rate: strength.rate) }
        let all = (0..<count).map { (bands[0][$0] + bands[1][$0] + bands[2][$0]) / 1.8 }
        func isPresent(_ beat: Int) -> Bool { all[max(0, beat - 3)...min(count - 1, beat + 3)].max()! >= 1 }
        let beats = follow(all, rate: strength.rate)
        guard beats.count >= minimumBeats else { return Trace() }
        let separate = bands.map { follow($0, rate: strength.rate) }

        // How well each band's own beats support each beat.
        let support = separate.map { own in Self.smoothed(beats.indices.map { i in Self.supports(own, beats, i) ? 1 : 0 }) }
        let agreement = beats.indices.map { i in
            // The best two of three, because one band may be silent.
            let values = support.map { $0[i] }.sorted()
            return (values[1] + values[2]) / 2
        }
        let exact = beats.map { Self.refined($0, all) }
        let unevenness = Self.unevenness(exact)
        let times = Self.evenedOut(exact).map { strength.start + $0 / strength.rate }
        let presence = Self.smoothed(beats.map { isPresent($0) ? 1 : 0 })
        func limit(_ i: Int) -> Double {
            let period = (exact[min(i + 1, exact.count - 1)] - exact[max(0, i - 1)]) / 2 / strength.rate
            return min(maximumUnevenness.share, maximumUnevenness.time / max(period, 0.1))
        }
        var trace = Trace(beats: times, agreement: agreement, unevenness: unevenness, presence: presence)
        var open: [PulseRun.Click] = []
        func close() {
            if open.count >= minimumBeats { trace.runs.append(PulseRun(clicks: open.enumerated().map { .init(time: $1.time, index: $0) })) }
            open = []
        }
        for i in beats.indices {
            if agreement[i] >= needed, unevenness[i] <= limit(i), presence[i] >= minimumPresence { open.append(.init(time: times[i], index: open.count)) } else { close() }
        }
        close()
        return trace
    }

    // MARK: Following the beat

    /// Finds the most convincing row of beats: strong new sounds on the beat, at a spacing that changes only gradually or
    /// rarely. Returns positions in `strength`.
    func follow(_ strength: [Float], rate: Double) -> [Int] {
        let shortest = Int(Self.fastest * rate), longest = Int(Self.slowest * rate), spacings = longest - shortest + 1, count = strength.count
        guard count > 2 * longest else { return [] }
        // A little either side also counts, because players are never exactly together.
        let gain: [Float] = strength.indices.map { i in
            var best = strength[i]
            if i > 0 { best = max(best, strength[i - 1] * 0.9) }
            if i + 1 < count { best = max(best, strength[i + 1] * 0.9) }
            return best - threshold
        }
        // People most readily feel a beat at about 100 a minute. A mild preference, to choose between half and double.
        let prior: [Float] = (shortest...longest).map { spacing in
            let octaves = log2(60 * rate / Double(spacing) / 100)
            return -priorWeight * Float(octaves * octaves) * Float(Double(spacing) / rate)
        }
        // From each spacing, how much a change to another costs.
        let reach: [ClosedRange<Int>] = (shortest...longest).map { spacing in
            let most = max(1, Int(Double(spacing) * 0.12))
            return max(0, spacing - most - shortest)...min(spacings - 1, spacing + most - shortest)
        }
        let cost: [[Float]] = reach.enumerated().map { now, before in
            before.map { -stiffness * abs(log(Float($0 + shortest) / Float(now + shortest))) }
        }
        var score = [Float](repeating: 0, count: count * spacings)
        var from = [Int16](repeating: -1, count: count * spacings)
        score.withUnsafeMutableBufferPointer { score in
            from.withUnsafeMutableBufferPointer { from in
                for time in 0..<count {
                    for now in 0..<spacings {
                        let spacing = now + shortest, previous = time - spacing, place = time * spacings + now
                        var best: Float = 0, choice: Int16 = -1
                        if previous >= 0 {
                            let row = previous * spacings, low = reach[now].lowerBound
                            cost[now].withUnsafeBufferPointer { cost in
                                for k in 0..<cost.count {
                                    let value = score[row + low + k] + cost[k]
                                    if value > best { best = value; choice = Int16(low + k) }
                                }
                            }
                        }
                        score[place] = best + gain[time] + prior[now]
                        from[place] = choice
                    }
                }
            }
        }
        var best = (place: 0, score: -Float.infinity)
        for place in ((count - longest) * spacings)..<(count * spacings) where score[place] > best.score { best = (place, score[place]) }
        var beats: [Int] = [], time = best.place / spacings, now = best.place % spacings
        while true {
            beats.append(time)
            let choice = Int(from[time * spacings + now])
            guard choice >= 0 else { break }
            time -= now + shortest
            now = choice
        }
        return beats.reversed()
    }

    // MARK: Preparing the sound

    /// Removes the local average and evens out loud and quiet passages, so a quiet verse counts as much as a loud chorus.
    static func evened(_ raw: [Float], rate: Double) -> [Float] {
        var total = [0.0], squares = [0.0]
        for value in raw { total.append(total.last! + Double(value)); squares.append(squares.last! + Double(value * value)) }
        let near = Int(0.4 * rate), wide = Int(4 * rate)
        let overall = sqrt(squares.last! / Double(max(1, raw.count)))
        return raw.indices.map { i in
            func bounds(_ reach: Int) -> (Int, Int) { (max(0, i - reach), min(raw.count, i + reach + 1)) }
            let (a, b) = bounds(near), (c, d) = bounds(wide)
            let mean = (total[b] - total[a]) / Double(b - a), long = (total[d] - total[c]) / Double(d - c)
            let spread = sqrt(max(0, (squares[d] - squares[c]) / Double(d - c) - long * long))
            // Near silence, small noises must not be blown up into beats.
            return Float(min(4, max(0, (Double(raw[i]) - mean) / max(spread, 0.1 * overall, 1e-6))))
        }
    }

    /// The exact place of the new sound at a beat, if there is one close by.
    private static func refined(_ beat: Int, _ strength: [Float]) -> Double {
        let near = max(0, beat - 4)...min(strength.count - 1, beat + 4)
        let sum = near.reduce(Float(0)) { $0 + strength[$1] }
        guard sum > 1 else { return Double(beat) }
        return Double(near.reduce(Float(0)) { $0 + Float($1) * strength[$1] } / sum)
    }

    /// Averaged with the beats either side, so one player's early note does not move the beat.
    private static func evenedOut(_ beats: [Double]) -> [Double] {
        beats.indices.map { i in
            let reach = min(1, i, beats.count - 1 - i)
            return beats[(i - reach)...(i + reach)].reduce(0, +) / Double(2 * reach + 1)
        }
    }

    /// Beats that jump about were probably put there to fit the notes. Four fifths of those nearby must be more even than this,
    /// so one bent beat is allowed.
    private static func unevenness(_ beats: [Double]) -> [Double] {
        let periods = zip(beats, beats.dropFirst()).map { $1 - $0 }
        let jumps = zip(periods, periods.dropFirst()).map { abs($1 / $0 - 1) }
        return beats.indices.map { i in
            let near = jumps[max(0, min(jumps.count - 1, i - 7))...min(jumps.count - 1, i + 6)].sorted()
            return near[near.count * 4 / 5]
        }
    }

    private static func supports(_ own: [Int], _ beats: [Int], _ i: Int) -> Bool {
        let spacing = i > 0 ? beats[i] - beats[i - 1] : beats[1] - beats[0]
        var low = 0, high = own.count
        while low < high { let middle = (low + high) / 2; if own[middle] < beats[i] { low = middle + 1 } else { high = middle } }
        let closest = [low - 1, low].filter(own.indices.contains).min { abs(own[$0] - beats[i]) < abs(own[$1] - beats[i]) }
        func step(_ n: Int) -> Double { n > 0 ? Double(own[n] - own[n - 1]) : own.count > 1 ? Double(own[1] - own[0]) : 0 }
        // A bass line often marks every second beat only. Halfway between two of its beats then counts too.
        if low > 0, low < own.count, abs(step(low) / Double(spacing) - 2) < 0.3 {
            let middle = Double(own[low] + own[low - 1]) / 2
            if abs(middle - Double(beats[i])) <= tolerance * Double(spacing) || min(beats[i] - own[low - 1], own[low] - beats[i]) <= Int(tolerance * Double(spacing)) { return true }
        }
        guard let closest, Double(abs(own[closest] - beats[i])) <= tolerance * Double(spacing) else { return false }
        // Many beats close together would match anything.
        return abs(step(closest) / Double(spacing) - 1) < 0.25
    }

    /// Average over the four beats either side.
    private static func smoothed(_ values: [Double]) -> [Double] {
        values.indices.map { i in
            let near = values[max(0, i - 4)...min(values.count - 1, i + 4)]
            return near.reduce(0, +) / Double(near.count)
        }
    }
}
