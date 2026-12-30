import Foundation

/// How the conducted beats sit against a pulse in the sound. Describes what happened; it is not a score.
public struct SoundComparison: Sendable {
    /// One conducted beat matched with its sound.
    public struct Point: Equatable, Sendable {
        public var time: Double
        /// Gesture time minus sound time, in seconds, averaged over about eight beats. Below zero means the gesture came first.
        public var gap: Double
        public var soundTempo: Double
        public var gestureTempo: Double
    }

    /// A stretch where the gap differed from what was usual in this video.
    public struct Moment: Equatable, Sendable {
        public var start: Double
        public var end: Double
        /// Largest difference from the usual gap, in seconds. Below zero means earlier than usual.
        public var change: Double
    }

    public struct TempoChange: Equatable, Sendable {
        public var time: Double
        public var from: Double
        public var to: Double
        /// Beats at the new tempo before the gesture was back at its usual gap; 0 means it moved with the change. Nil if
        /// that was not seen.
        public var beatsToSettle: Int?
    }

    /// How the counting relates. Clicks may mark half or double the conducted beat.
    public enum Relation: Equatable, Sendable {
        case same
        case clicksPerBeat(Int)
        case beatsPerClick(Int)
        /// The two pulses do not line up, so no gap is reported.
        case unrelated
    }

    public var relation = Relation.unrelated
    public var points: [Point] = []
    public var usualGap: Double?
    /// The beats and sounds could not be paired reliably, so early and late are not reported.
    public var isUnclear = false
    public var moments: [Moment] = []
    public var changes: [TempoChange] = []
    /// Sounds per minute over the whole video, or nil if the tempo changed.
    public var steadyTempo: Double?
    public var tempoRange: ClosedRange<Double>?

    /// Gap changes smaller than this are not reported. Video frames, the wrist's low point and the distance the sound
    /// travels each add uncertainty of this order.
    public static let smallestChange = 0.05

    /// Past about a third of a beat, "very early" for one click and "very late" for the one before look the same.
    static let clearShare = 0.35
    /// With more clicks than this lacking a beat, a pairing can slip to the next beat unnoticed.
    static let requiredBeats = 0.8

    public init(runs separate: [PulseRun], gesture: [Double]) {
        let runs = Self.joined(separate)
        let pulses = runs.map(Pulse.init)
        let all = pulses.flatMap(\.periods).sorted()
        guard !all.isEmpty else { return }
        let slow = all[all.count * 95 / 100], fast = all[all.count * 5 / 100]
        tempoRange = (60 / slow)...(60 / fast)
        if slow / fast < 1.03 {
            // Leaves out the odd long or short beat, such as a metronome being restarted.
            let typical = ClickDetector.median(all[...])
            let even = all.filter { abs($0 / typical - 1) < 0.1 }
            steadyTempo = 60 * Double(even.count) / even.reduce(0, +)
        }
        let found = pulses.map { $0.changes() }
        changes = found.flatMap { $0.map(\.change) }

        relation = Self.relation(pulses, gesture)
        guard relation != .unrelated else { return }
        let matches = pulses.map { Self.match($0, gesture, relation) }
        let gaps = matches.flatMap { $0.map(\.gap) }
        guard gaps.count >= 8 else { isUnclear = true; return }
        // A value that really occurred: averaging the middle two could land between two habits.
        let usual = gaps.sorted()[gaps.count / 2]
        usualGap = usual

        let smooth = matches.map(Self.smoothed)
        let scatter = ClickDetector.median(zip(matches, smooth).flatMap { m, s in zip(m, s).compactMap { a, b in b.map { abs(a.gap - $0) } } }[...])
        let limit = max(Self.smallestChange, 2 * scatter)

        var settled: [TempoChange] = []
        for (n, pulse) in pulses.enumerated() {
            let matched = matches[n]
            var changing: [ClosedRange<Double>] = []
            for item in found[n] {
                var change = item.change
                let after = matched.filter { $0.index >= item.start }
                let first = after.indices.first { i in
                    let next = after[i..<min(i + 4, after.count)]
                    // One stray beat in four is allowed, but not the first.
                    let near = next.filter { abs($0.gap - usual) < limit * 1.5 }.count
                    return next.count == 4 && near >= 3 && abs(after[i].gap - usual) < limit * 1.5
                        && abs(ClickDetector.median(next.map { $0.gap - usual }[...])) < limit
                }
                change.beatsToSettle = first.map { max(0, after[$0].index - item.start - 1) }
                settled.append(change)
                changing.append(change.time...(first.map { after[$0].time } ?? pulse.run.end))
            }
            append(matched, smooth[n], pulse, usual, limit, changing)
            var beat = pulse.periods.isEmpty ? 0 : ClickDetector.median(pulse.periods[...])
            if case .beatsPerClick(let count) = relation { beat /= Double(count) }
            // A late reaction to a new tempo is expected, so it is not held against the pairing.
            let far = zip(matched, smooth[n]).filter { match, gap in
                abs(gap ?? 0) > Self.clearShare * beat && !changing.contains { $0.contains(match.time) }
            }
            if far.count >= 4 { isUnclear = true }
        }
        changes = settled
        if relation == .same, Double(gaps.count) < Self.requiredBeats * Double(pulses.reduce(0) { $0 + $1.times.count }) { isUnclear = true }
        if isUnclear {
            usualGap = nil
            points = []
            moments = []
            for i in changes.indices { changes[i].beatsToSettle = nil }
        }
    }

    private mutating func append(_ matched: [Match], _ smooth: [Double?], _ pulse: Pulse, _ usual: Double, _ limit: Double,
                                 _ changing: [ClosedRange<Double>]) {
        var open: (moment: Moment, count: Int)?
        func close() -> Moment? { open.flatMap { $0.count >= 4 ? $0.moment : nil } }
        for (i, match) in matched.enumerated() {
            guard let gap = smooth[i], let sound = pulse.period(at: match.index), let own = Self.gesturePeriod(matched, i) else { continue }
            let scale: Double
            if case .clicksPerBeat(let count) = relation { scale = Double(count) } else { scale = 1 }
            points.append(Point(time: match.time, gap: gap, soundTempo: 60 / (sound * scale), gestureTempo: 60 / (own * scale)))
            // Catching up after a tempo change is reported separately.
            let change = changing.contains { $0.contains(match.time) } ? 0 : gap - usual
            if let current = open, abs(change) >= limit, (change < 0) == (current.moment.change < 0) {
                open!.moment.end = match.time
                open!.count += 1
                if abs(change) > abs(current.moment.change) { open!.moment.change = change }
            } else {
                if let done = close() { moments.append(done) }
                open = abs(change) >= limit ? (Moment(start: match.time, end: match.time, change: change), 1) : nil
            }
        }
        if let done = close() { moments.append(done) }
    }

    // MARK: The sound

    /// Runs separated by about one beat are one pulse whose tempo jumped.
    static func joined(_ runs: [PulseRun]) -> [PulseRun] {
        var result: [PulseRun] = []
        for run in runs {
            guard let last = result.last, let end = last.clicks.last else { result.append(run); continue }
            let before = Pulse(last).periods.last ?? 0, after = Pulse(run).periods.first ?? 0
            let pause = run.start - last.end, typical = (before + after) / 2
            guard typical > 0, pause < typical * 1.6 else { result.append(run); continue }
            result[result.count - 1].clicks += run.clicks.map { .init(time: $0.time, index: $0.index + end.index + 1) }
        }
        return result
    }

    struct Pulse {
        let run: PulseRun
        /// Length of each beat, from one index to the next, with unheard ones spread evenly.
        let periods: [Double]
        let times: [Double]

        init(_ run: PulseRun) {
            self.run = run
            var times = [run.start]
            for (a, b) in zip(run.clicks, run.clicks.dropFirst()) {
                let steps = b.index - a.index
                for k in 1...max(1, steps) { times.append(a.time + (b.time - a.time) * Double(k) / Double(max(1, steps))) }
            }
            self.times = times
            periods = zip(times, times.dropFirst()).map { $1 - $0 }
        }

        /// Average beat length around one beat.
        func period(at index: Int) -> Double? {
            let low = max(0, index - 2), high = min(times.count - 1, index + 2)
            return high > low ? (times[high] - times[low]) / Double(high - low) : nil
        }

        /// Lasting changes of 4% or more, whether sudden or gradual.
        func changes() -> [(start: Int, change: TempoChange)] {
            guard periods.count >= 8 else { return [] }
            // The middle value, so that one long or short beat is not mistaken for a new tempo.
            func typical(_ range: Range<Int>) -> Double { ClickDetector.median(periods[range].sorted()[...]) }
            let changing = (4...(periods.count - 4)).filter { abs(typical(($0 - 4)..<$0) / typical($0..<($0 + 4)) - 1) >= 0.04 }
            var groups: [ClosedRange<Int>] = []
            for i in changing {
                if let last = groups.last, i - last.upperBound <= 2 { groups[groups.count - 1] = last.lowerBound...i } else { groups.append(i...i) }
            }
            return groups.compactMap { group in
                let before = typical(max(0, group.lowerBound - 4)..<group.lowerBound)
                let after = typical(group.upperBound..<min(periods.count, group.upperBound + 4))
                guard abs(before / after - 1) >= 0.04 else { return nil }
                let start = (max(0, group.lowerBound - 1)..<periods.count).first { abs(periods[$0] / before - 1) > 0.02 } ?? group.lowerBound
                return (start, TempoChange(time: times[start], from: 60 / before, to: 60 / after, beatsToSettle: nil))
            }
        }
    }

    // MARK: Matching the gesture

    struct Match {
        var index: Int
        var time: Double
        var gap: Double
    }

    private static func relation(_ pulses: [Pulse], _ gesture: [Double]) -> Relation {
        var ratios: [Double] = []
        for (a, b) in zip(gesture, gesture.dropFirst()) {
            for pulse in pulses where a >= pulse.run.start && b <= pulse.run.end {
                guard let index = pulse.times.lastIndex(where: { $0 <= a }), let period = pulse.period(at: index) else { continue }
                ratios.append((b - a) / period)
            }
        }
        guard ratios.count >= 6 else { return .unrelated }
        let typical = ClickDetector.median(ratios[...])
        func near(_ value: Double) -> Bool { abs(typical / value - 1) < 0.1 }
        if near(1) { return .same }
        for count in 2...4 {
            if near(Double(count)) { return .clicksPerBeat(count) }
            if near(1 / Double(count)) { return .beatsPerClick(count) }
        }
        return .unrelated
    }

    /// Pairs each sound with a conducted beat. A pair must be close to the last gap or to zero, so the pairing can follow
    /// a drift or a late reaction, and return afterwards, without slipping by a whole beat.
    private static func match(_ pulse: Pulse, _ gesture: [Double], _ relation: Relation) -> [Match] {
        var matches: [Match] = [], last = 0.0, unmatched = 0, used = -1
        for (index, sound) in pulse.times.enumerated() {
            guard let period = pulse.period(at: index) else { continue }
            var spacing = period
            if case .beatsPerClick(let count) = relation { spacing /= Double(count) }
            var best: (n: Int, cost: Double)?
            for n in gesture.indices where n > used && abs(gesture[n] - sound) < 1.2 * period {
                let gap = gesture[n] - sound, cost = abs(gap - last) + abs(gap)
                if min(abs(gap - last), abs(gap)) <= 0.35 * spacing, cost < best?.cost ?? .infinity { best = (n, cost) }
            }
            // When there are more clicks than beats, most clicks have no beat of their own.
            if case .clicksPerBeat = relation, let found = best, abs(gesture[found.n] - sound) > period / 2 { best = nil }
            guard let best else {
                unmatched += 1
                if unmatched > 4 { last = 0 }
                continue
            }
            last = gesture[best.n] - sound
            used = best.n
            unmatched = 0
            matches.append(Match(index: index, time: sound, gap: last))
        }
        return withoutPattern(matches)
    }

    /// The low point falls slightly early or late depending on the beat of the bar. Where that repeats clearly, remove it,
    /// leaving the timing itself.
    private static func withoutPattern(_ matches: [Match]) -> [Match] {
        guard matches.count >= 24 else { return matches }
        let smooth = smoothed(matches)
        let rest = zip(matches, smooth).map { $1.map { [gap = $0.gap] in gap - $0 } }
        func size(_ values: [Double]) -> Double { values.reduce(0) { $0 + $1 * $1 } }
        let before = size(rest.compactMap { $0 })
        var best: (left: Double, offsets: [Int: Double], bar: Int)?
        for bar in 2...4 {
            var groups: [Int: [Double]] = [:]
            for (match, value) in zip(matches, rest) { if let value { groups[match.index % bar, default: []].append(value) } }
            let offsets = groups.mapValues { ClickDetector.median($0[...]) }
            let left = size(zip(matches, rest).compactMap { match, value in value.map { $0 - offsets[match.index % bar]! } })
            // A longer bar always fits a little better, so it has to earn its place.
            if left < (best?.left ?? before * 0.7) * (best == nil ? 1 : 0.85) { best = (left, offsets, bar) }
        }
        guard let best else { return matches }
        return matches.map { match in
            var match = match
            match.gap -= best.offsets[match.index % best.bar] ?? 0
            return match
        }
    }

    /// Average over the beats up to four either side, leaving out the most extreme on each side.
    private static func smoothed(_ matches: [Match]) -> [Double?] {
        matches.indices.map { i in
            let near = matches[max(0, i - 8)...min(matches.count - 1, i + 8)].filter { abs($0.index - matches[i].index) <= 4 }.map(\.gap).sorted()
            guard near.count >= 4 else { return nil }
            let kept = near.count >= 7 ? near.dropFirst().dropLast() : near[...]
            return kept.reduce(0, +) / Double(kept.count)
        }
    }

    private static func gesturePeriod(_ matches: [Match], _ i: Int) -> Double? {
        let a = matches[max(0, i - 4)], b = matches[min(matches.count - 1, i + 4)]
        guard b.index > a.index else { return nil }
        return ((b.time + b.gap) - (a.time + a.gap)) / Double(b.index - a.index)
    }
}
