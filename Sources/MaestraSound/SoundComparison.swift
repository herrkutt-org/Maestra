import Foundation

/// How the conducted beats sit against a pulse in the sound. Describes what happened; it is not a score.
public struct SoundComparison: Sendable {
    /// One conducted beat matched with its sound.
    public struct Point: Equatable, Sendable {
        public var time: Double
        /// Gesture time minus sound time, in seconds, averaged over about eight beats. Below zero means the gesture came first.
        /// With `usesBarPattern` it is the change from the usual timing instead.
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
        /// The same difference in beats, when the bar pattern was followed.
        public var beats: Double?
        /// Most of it was about half a beat from the usual timing, where early and late can't be told apart by ear.
        public var isHalfway = false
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
    /// Timing came from the shape of the bar, because single beats could not be paired reliably.
    public var usesBarPattern = false
    public var moments: [Moment] = []
    public var changes: [TempoChange] = []
    /// Sounds per minute over the whole video, or nil if the tempo changed.
    public var steadyTempo: Double?
    public var tempoRange: ClosedRange<Double>?
    /// How music was counted to match the gesture: 2 when two beats were heard for each conducted one, -2 for the reverse.
    /// Empty when it was counted as heard. Which beat of music counts is a matter of taste, so this is not a disagreement.
    public var recounted: [Int] = []
    /// Gap changes smaller than this are not reported for this kind of sound.
    public private(set) var smallestReported = Self.smallestChange

    /// Gap changes smaller than this are not reported. Video frames, the wrist's low point and the distance the sound
    /// travels each add uncertainty of this order.
    public static let smallestChange = 0.05
    /// The beat of music is less exact than a click: players are never quite together.
    static let smallestMusicChange = 0.08

    /// Past about a third of a beat, "very early" for one click and "very late" for the one before look the same.
    static let clearShare = 0.35
    /// With more clicks than this lacking a beat, a pairing can slip to the next beat unnoticed.
    static let requiredBeats = 0.8

    /// - Parameter path: The dominant hand's path, used when single beats cannot be paired. Slow for long videos, so call
    ///   this away from the main thread.
    public init(runs heard: [PulseRun], gesture: [Double], path: [GesturePoint] = [], kind: SoundKind = .metronome) {
        var separate = heard
        let isMusic = kind != .metronome
        if isMusic {
            smallestReported = Self.smallestMusicChange
            let counted = heard.map { Self.counted($0, like: gesture) }
            separate = counted.map(\.run)
            recounted = Set(counted.map(\.by)).subtracting([1]).sorted()
        }
        let runs = Self.joined(separate)
        let pulses = runs.map(Pulse.init)
        let all = pulses.flatMap(\.periods).sorted()
        guard !all.isEmpty else { return }
        let slow = all[all.count * 95 / 100], fast = all[all.count * 5 / 100]
        tempoRange = (60 / slow)...(60 / fast)
        if slow / fast < (isMusic ? 1.08 : 1.03) {
            // Leaves out the odd long or short beat, such as a metronome being restarted.
            let typical = ClickDetector.median(all[...])
            let even = all.filter { abs($0 / typical - 1) < 0.1 }
            steadyTempo = 60 * Double(even.count) / even.reduce(0, +)
        }
        let found = pulses.map { isMusic ? $0.changes(of: 0.08, isSmoothed: true) : $0.changes(of: 0.04) }
        changes = found.flatMap { $0.map(\.change) }

        relation = Self.relation(pulses, gesture)
        guard relation != .unrelated else { return }
        let matches = pulses.map { Self.match($0, gesture, relation) }
        let gaps = matches.flatMap { $0.map(\.gap) }
        guard gaps.count >= 8 else {
            isUnclear = true
            followBars(pulses, path)
            return
        }
        // A value that really occurred: averaging the middle two could land between two habits.
        let usual = gaps.sorted()[gaps.count / 2]
        usualGap = usual

        let smooth = matches.map(Self.smoothed)
        let scatter = ClickDetector.median(zip(matches, smooth).flatMap { m, s in zip(m, s).compactMap { a, b in b.map { abs(a.gap - $0) } } }[...])
        let limit = max(smallestReported, 2 * scatter)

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
                    // The wider limit for music could otherwise hide the few beats of a quick catch-up.
                    let isTogether = !isMusic || next.allSatisfy { abs($0.gap - usual) < limit * 2 }
                    return next.count == 4 && isTogether && near >= 3 && abs(after[i].gap - usual) < limit * 1.5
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
            followBars(pulses, path)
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

    // MARK: Following the bar

    /// Changes smaller than this are not reported from the bar pattern, which averages over about three bars.
    static let smallestPatternChange = 0.1

    /// Reports changes only. The shape says how timing moved, but not exactly where within it the beat is felt.
    private mutating func followBars(_ pulses: [Pulse], _ path: [GesturePoint]) {
        guard relation == .same, !path.isEmpty, let pulse = pulses.max(by: { $0.times.count < $1.times.count }),
              let pattern = BarPattern.find(path: path, times: pulse.times) else { return }
        let late = pattern.shift
        // Steadily gaining or losing several beats is a different tempo, not early or late.
        guard late.max()! - late.min()! < 3 else {
            relation = .unrelated
            isUnclear = false
            return
        }
        let usual = Self.commonest(late)
        var found: [(point: Point, beats: Double)] = []
        for (i, value) in late.enumerated() {
            guard let period = pulse.period(at: i) else { continue }
            let low = max(0, i - 2), high = min(late.count - 1, i + 2)
            // Falling behind by a share of a beat for every beat means a slower gesture.
            let slope = (late[high] - late[low]) / Double(high - low), change = value - usual
            found.append((Point(time: pulse.times[i], gap: change * period, soundTempo: 60 / period, gestureTempo: 60 / period / (1 + slope)), change))
        }
        isUnclear = false
        usesBarPattern = true
        points = found.map(\.point)
        moments = Self.patternMoments(found)
    }

    /// The gap held most: the middle of the narrowest band holding a quarter of them. When two are as common, the earlier in
    /// the video wins.
    private static func commonest(_ gaps: [Double]) -> Double {
        let sorted = gaps.sorted(), size = max(4, gaps.count / 4)
        let widths = (0...(sorted.count - size)).map { sorted[$0 + size - 1] - sorted[$0] }
        let narrow = max(widths.min()! * 1.5, 0.12)
        let bands = widths.indices.filter { widths[$0] <= narrow }.map { sorted[$0]...sorted[$0 + size - 1] }
        func firstTime(_ band: ClosedRange<Double>) -> Int {
            let places = gaps.indices.filter { band.contains(gaps[$0]) }
            return places[places.count / 2]
        }
        let band = bands.min { firstTime($0) < firstTime($1) }!
        return (band.lowerBound + band.upperBound) / 2
    }

    private static func patternMoments(_ found: [(point: Point, beats: Double)]) -> [Moment] {
        typealias Item = (point: Point, beats: Double)
        func peak(_ items: [Item]) -> Double { items.map { abs($0.point.gap) }.max() ?? 0 }
        var groups: [[Item]] = [], open: [Item] = []
        for item in found {
            let now = item.point.gap, most = peak(open)
            let continues = open.last.map { ($0.point.gap < 0) == (now < 0) && item.point.time - $0.point.time < 4 } ?? true
            // Coming a good part of the way back starts a new moment, so one long stretch does not hide two different ones.
            if !continues || abs(now) < smallestPatternChange || (most > 3 * smallestPatternChange && abs(now) < 0.65 * most) {
                groups.append(open)
                open = []
            }
            if abs(now) >= smallestPatternChange { open.append(item) }
        }
        groups.append(open)
        // Put back together neighbours that turned out to be alike.
        var merged: [[Item]] = []
        for group in groups where !group.isEmpty {
            if let last = merged.last, group[0].point.time - last[last.count - 1].point.time < 4,
               (last[0].point.gap < 0) == (group[0].point.gap < 0), min(peak(last), peak(group)) >= 0.75 * max(peak(last), peak(group)) {
                merged[merged.count - 1] += group
            } else {
                merged.append(group)
            }
        }
        return merged.filter { $0.count >= 4 }.map { group in
            let most = group.max { abs($0.beats) < abs($1.beats) }!
            let halfway = group.filter { abs(abs($0.beats) - 0.5) < 0.15 }.count
            return Moment(start: group[0].point.time, end: group[group.count - 1].point.time, change: most.point.gap, beats: most.beats,
                          isHalfway: Double(halfway) >= 0.6 * Double(group.count))
        }
    }

    // MARK: The sound

    /// Runs separated by about one beat are one pulse whose tempo jumped.
    static func joined(_ runs: [PulseRun]) -> [PulseRun] {
        var result: [PulseRun] = []
        for run in runs {
            guard let last = result.last, let end = last.clicks.last else { result.append(run); continue }
            let before = Pulse(last).periods.last ?? 0, after = Pulse(run).periods.first ?? 0
            let pause = run.start - last.end, typical = (before + after) / 2
            // A metronome that was drowned out for a while carries on exactly where it should.
            let beats = (pause / max(typical, 0.01)).rounded(), carriesOn = abs(before / max(after, 0.01) - 1) < 0.02 && beats <= 12
                && abs(pause - beats * typical) < 0.05 * typical
            guard typical > 0, pause < typical * 1.6 || carriesOn else { result.append(run); continue }
            let skipped = carriesOn ? Int(beats) : 1
            result[result.count - 1].clicks += run.clicks.map { .init(time: $0.time, index: $0.index + end.index + skipped) }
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

        /// Lasting changes of at least the given share, whether sudden or gradual.
        /// Smoothed beats start to move before the change itself, so there the halfway point is used.
        func changes(of least: Double, isSmoothed: Bool = false) -> [(start: Int, change: TempoChange)] {
            guard periods.count >= 8 else { return [] }
            // The middle value, so that one long or short beat is not mistaken for a new tempo.
            func typical(_ range: Range<Int>) -> Double { ClickDetector.median(periods[range].sorted()[...]) }
            let changing = (4...(periods.count - 4)).filter { abs(typical(($0 - 4)..<$0) / typical($0..<($0 + 4)) - 1) >= least }
            var groups: [ClosedRange<Int>] = []
            for i in changing {
                if let last = groups.last, i - last.upperBound <= 2 { groups[groups.count - 1] = last.lowerBound...i } else { groups.append(i...i) }
            }
            return groups.compactMap { group in
                let before = typical(max(0, group.lowerBound - 4)..<group.lowerBound)
                let after = typical(group.upperBound..<min(periods.count, group.upperBound + 4))
                guard abs(before / after - 1) >= least else { return nil }
                let moved = isSmoothed ? abs(after / before - 1) / 2 : 0.02
                let start = (max(0, group.lowerBound - 1)..<periods.count).first { abs(periods[$0] / before - 1) > moved } ?? group.lowerBound
                return (start, TempoChange(time: times[start], from: 60 / before, to: 60 / after, beatsToSettle: nil))
            }
        }
    }

    // MARK: Counting music like the conductor

    /// The same music counted in the conductor's beats, when they feel it twice, three or four times as slow or fast.
    /// Among the possible beats, takes those nearest the gesture; early or late by half a beat can't be told from this.
    static func counted(_ run: PulseRun, like gesture: [Double]) -> (run: PulseRun, by: Int) {
        let pulse = Pulse(run), inside = gesture.filter { $0 >= run.start && $0 <= run.end }
        let ratios = zip(inside, inside.dropFirst()).compactMap { a, b -> Double? in
            pulse.times.lastIndex { $0 <= a }.flatMap(pulse.period).map { (b - a) / $0 }
        }
        guard ratios.count >= 6 else { return (run, 1) }
        let typical = ClickDetector.median(ratios.sorted()[...])
        for count in 2...4 {
            if abs(typical / Double(count) - 1) < 0.12 {
                func distance(_ side: Int) -> Double {
                    let kept = stride(from: side, to: pulse.times.count, by: count).map { pulse.times[$0] }
                    let gaps = kept.compactMap { time in inside.map { abs($0 - time) }.min() }.sorted()
                    return gaps.isEmpty ? .infinity : ClickDetector.median(gaps[...])
                }
                let side = (0..<count).min { distance($0) < distance($1) }!
                let kept = stride(from: side, to: pulse.times.count, by: count).enumerated().map { PulseRun.Click(time: pulse.times[$1], index: $0) }
                return (PulseRun(clicks: kept), count)
            }
            if abs(typical * Double(count) - 1) < 0.12 {
                var times: [Double] = []
                for (a, b) in zip(pulse.times, pulse.times.dropFirst()) { for k in 0..<count { times.append(a + (b - a) * Double(k) / Double(count)) } }
                times.append(run.end)
                return (PulseRun(clicks: times.enumerated().map { .init(time: $1, index: $0) }), -count)
            }
        }
        return (run, 1)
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
