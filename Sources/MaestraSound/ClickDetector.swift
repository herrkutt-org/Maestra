import Foundation

/// A stretch of evenly spaced sounds. The spacing may change gradually or in a step.
public struct PulseRun: Codable, Equatable, Sendable {
    public struct Click: Codable, Equatable, Sendable {
        public init(time: Double, index: Int) {
            self.time = time
            self.index = index
        }

        public var time: Double
        /// Counts every pulse in the run, including ones that were not heard, so gaps are visible.
        public var index: Int
    }
    public var clicks: [Click]
    public init(clicks: [Click]) { self.clicks = clicks }
    public var start: Double { clicks.first?.time ?? 0 }
    public var end: Double { clicks.last?.time ?? 0 }
}

/// Finds a metronome in a recording. Anything that is not a clear, even pulse is left out, not guessed at.
public struct ClickDetector {
    /// 30 to 300 clicks a minute.
    public var periods = 0.2...2.0
    public var minimumClicks = 12
    /// The largest change from one gap to the next, as a share of the gap, allowed in four fifths of a run. Chance
    /// patterns in ordinary sound are typically even but have a ragged fifth, so an average would let them through.
    public var maximumUnevenness = 0.02

    public init() {}

    public func detect(_ url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> [PulseRun] {
        runs(in: try await SoundEnvelope.read(url, progress: progress))
    }

    /// Sounds weaker than this are not used to find a metronome.
    public static let usableSalience = 0.3

    /// A sound that starts suddenly.
    public struct Onset: Codable, Equatable, Sendable {
        public var time: Double
        /// Prominence compared with the strongest nearby sounds, from 0 to 1.
        public var salience: Double
    }

    /// Every sudden sound, including ones too weak to use, for a diagnostic file.
    public func onsets(of url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> [Onset] {
        onsets(in: try await SoundEnvelope.read(url, progress: progress), minimumSalience: 0.1)
    }

    /// Finds the metronome again from saved sounds.
    public func runs(from onsets: [Onset]) -> [PulseRun] { chains(onsets.filter { $0.salience >= Self.usableSalience }).filter(isClear) }

    func runs(in envelope: SoundEnvelope) -> [PulseRun] { chains(onsets(in: envelope)).filter(isClear) }

    // MARK: Sounds that start suddenly

    func onsets(in envelope: SoundEnvelope, minimumSalience: Double = Self.usableSalience) -> [Onset] {
        let flux = envelope.onsets.map(Double.init)
        guard flux.count > 20 else { return [] }
        let step = Double(SoundEnvelope.hop) / SoundEnvelope.sampleRate
        // The usual level nearby, so steady noise and music are not counted. Sampled, because it changes slowly.
        let reach = Int(0.4 / step), stride = 20
        let floor = Swift.stride(from: 0, to: flux.count, by: stride).map { centre in
            Self.median(flux[max(0, centre - reach)..<min(flux.count, centre + reach)])
        }
        let height = flux.indices.map { max(0, flux[$0] - floor[$0 / stride]) }
        var peaks: [(index: Int, height: Double)] = []
        for i in 1..<(height.count - 1) where height[i] > 0 && height[i] > height[i - 1] && height[i] >= height[i + 1] {
            // One sound can cause several peaks close together. Keep the strongest.
            if let last = peaks.last, Double(i - last.index) * step < 0.06 {
                if height[i] > last.height { peaks[peaks.count - 1] = (i, height[i]) }
            } else {
                peaks.append((i, height[i]))
            }
        }
        var result: [Onset] = []
        var low = 0, high = 0
        for peak in peaks {
            while Double(peak.index - peaks[low].index) * step > 2.5 { low += 1 }
            while high < peaks.count, Double(peaks[high].index - peak.index) * step <= 2.5 { high += 1 }
            let strongest = peaks[low..<high].map(\.height).sorted(by: >).prefix(3)
            let salience = min(1, peak.height / (strongest.reduce(0, +) / Double(strongest.count)))
            if salience >= minimumSalience {
                result.append(Onset(time: attack(near: envelope.time(ofOnset: Double(peak.index)), in: envelope), salience: salience))
            }
        }
        return result
    }

    /// The moment the sound begins, to about a millisecond.
    private func attack(near time: Double, in envelope: SoundEnvelope) -> Double {
        let level = envelope.level
        let centre = Int((time - envelope.start) * 1000)
        let range = max(0, centre - 20)..<min(level.count, centre + 30)
        guard let loudest = range.max(by: { level[$0] < level[$1] }) else { return time }
        // Judge the rise from the noise just before it, so a noisy room does not make the sound seem to start early.
        let before = level[max(0, centre - 120)..<max(1, range.lowerBound)].sorted()
        let quiet = before.isEmpty ? 0 : before[before.count * 95 / 100]
        let threshold = max(level[loudest] * 0.3, min(quiet * 1.2, level[loudest] * 0.8))
        var i = loudest
        // Walk back to the start, allowing brief dips within the sound.
        while i > range.lowerBound, (max(range.lowerBound, i - 3)..<i).contains(where: { level[$0] >= threshold }) { i -= 1 }
        while level[i] < threshold { i += 1 }
        return envelope.start + Double(i) / 1000
    }

    // MARK: Even spacing

    private struct State {
        var previous: Int // onset index
        var steps: Int // pulses since the previous onset; more than 1 means some were not heard
        var period: Double
        var score: Double
        var from: Int? // state at the previous onset, or nil at the start of a run
    }

    /// Links onsets into the runs that best explain them, rewarding strong sounds and penalising uneven spacing.
    func chains(_ onsets: [Onset]) -> [PulseRun] {
        let worth = 0.25, uneven = 8.0, unheard = 0.5, newRun = 2.0
        var states: [[State]] = []
        // Best way to have finished a run at or before each onset.
        var finished: [(score: Double, onset: Int, state: Int)?] = []
        var first = 0

        for (i, onset) in onsets.enumerated() {
            var here: [State] = []
            while onset.time - onsets[first].time > periods.upperBound * 1.5 { first += 1 }
            for j in first..<i {
                let gap = onset.time - onsets[j].time
                for steps in 1...3 {
                    let period = gap / Double(steps)
                    guard periods.contains(period) else { continue }
                    let gain = onset.salience - worth - unheard * Double(steps - 1)
                    // Start a run here, after the best earlier run.
                    var best = State(previous: j, steps: steps, period: period,
                                     score: gain + onsets[j].salience - worth - newRun + (j > 0 ? finished[j - 1]?.score ?? 0 : 0), from: nil)
                    for (s, state) in states[j].enumerated() {
                        let score = state.score + gain - uneven * abs(log(period / state.period))
                        if score > best.score { best.score = score; best.from = s }
                    }
                    here.append(best)
                }
            }
            states.append(here)
            var best = i > 0 ? finished[i - 1] : nil
            if let top = here.indices.max(by: { here[$0].score < here[$1].score }), here[top].score > best?.score ?? 0 {
                best = (here[top].score, i, top)
            }
            finished.append(best)
        }

        var runs: [PulseRun] = []
        var end = finished.last ?? nil
        while let last = end {
            var path: [(onset: Int, steps: Int)] = [], onset = last.onset, index: Int? = last.state, start = 0
            while let s = index {
                let state = states[onset][s]
                path.append((onset, state.steps))
                start = state.previous
                onset = state.previous
                index = state.from
            }
            var clicks = [PulseRun.Click(time: onsets[start].time, index: 0)]
            for link in path.reversed() { clicks.append(.init(time: onsets[link.onset].time, index: clicks.last!.index + link.steps)) }
            runs.append(PulseRun(clicks: clicks))
            end = start > 0 ? finished[start - 1] : nil
        }
        return runs.reversed()
    }

    /// Chance alignments of ordinary sounds are never this even for this long.
    func isClear(_ run: PulseRun) -> Bool {
        guard run.clicks.count >= minimumClicks, let last = run.clicks.last,
              Double(run.clicks.count) >= 0.75 * Double(last.index + 1) else { return false }
        let gaps = zip(run.clicks, run.clicks.dropFirst()).map { ($1.time - $0.time) / Double($1.index - $0.index) }
        let unevenness = zip(gaps, gaps.dropFirst()).map { abs($1 - $0) / (($0 + $1) / 2) }
        return unevenness.sorted()[unevenness.count * 4 / 5] <= maximumUnevenness
    }

    static func median(_ values: ArraySlice<Double>) -> Double {
        let sorted = values.sorted(), n = sorted.count
        guard n > 0 else { return 0 }
        return n % 2 == 1 ? sorted[n / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2
    }
}
