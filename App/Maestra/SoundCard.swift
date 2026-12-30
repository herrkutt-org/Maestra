import Charts
import MaestraMotion
import MaestraSound
import MaestraStore
import SwiftUI

/// Compares the gesture with the sound in the video. A live ensemble is not supported yet.
struct SoundCard: View {
    let session: Session
    let video: URL
    let track: MotionTrack
    let beats: BeatAnalysis
    let onSelect: (Double) -> Void
    @EnvironmentObject private var store: SessionStore

    private enum Phase { case asking, listening(Double), comparing, done(SoundRecord, SoundComparison), failed(String) }
    @State private var phase = Phase.asking
    @State private var setting = ""
    @State private var task: Task<Void, Never>?
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Conducting and sound").font(.system(.title3, design: .serif))
            switch phase {
            case .asking: question
            case .listening(let progress):
                Text("Listening").foregroundStyle(Theme.secondary)
                ProgressView(value: progress)
                Button("Cancel") { cancel() }.frame(minHeight: 44)
            case .comparing:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Comparing with your gesture").foregroundStyle(Theme.secondary)
                }
            case .done(let record, let comparison):
                SoundResult(record: record, comparison: comparison, duration: session.duration, gestureTempo: beats.tempo, onSelect: onSelect)
                Button("Listen again or change") { phase = .asking }.frame(minHeight: 44)
            case .failed(let message):
                Text(message).foregroundStyle(Theme.secondary)
                Button("Back") { phase = .asking }.frame(minHeight: 44)
            }
        }
        .card()
        .onAppear(perform: open)
        .onDisappear(perform: cancel)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What is the sound in this video?").font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                Label("Metronome", systemImage: "metronome")
                Text("You follow a known pulse. Play it through a speaker so the phone can hear it.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("Setting, if you know it")
                    TextField("e.g. 80", text: $setting)
                        .multilineTextAlignment(.trailing)
                        .numberKeyboard()
                        .focused($isTyping)
                        .frame(minHeight: 44)
                }
                Button { listen(.metronome) } label: { Text("Compare with metronome").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Theme.background)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label("Recorded music", systemImage: "music.note")
                Text("You follow the music. Works best with a clear beat, played through a speaker. Slow, lyrical or rubato passages are often too unclear, and Maestra will say so.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { listen(.recordedMusic) } label: { Text("Compare with music").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Theme.background)
            }
            Divider()
            later("Live ensemble", "music.mic", "Coming later. Live recordings may pick up students' voices, so the sound will stay on this iPhone.")
            Label("The sound is analysed on this iPhone. It is never uploaded.", systemImage: "lock")
                .font(.footnote).foregroundStyle(Theme.secondary)
        }
    }

    private func later(_ title: String, _ icon: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
            Text(detail).font(.footnote)
        }
        .foregroundStyle(Theme.secondary)
        .accessibilityElement(children: .combine)
    }

    private func open() {
        guard case .asking = phase, let record = store.sound(for: session) else { return }
        setting = record.setting.map { $0.formatted(.number.grouping(.never)) } ?? ""
        guard record.isCurrent else { return }
        task = Task { await compare(record) }
    }

    /// Following the shape of the bar takes a moment, so it is done in the background.
    private func compare(_ record: SoundRecord) async {
        phase = .comparing
        let gesture = beats.beats.map(\.time), track = track, dominant = session.dominant
        let comparison = await Task.detached(priority: .userInitiated) {
            SoundComparison(runs: record.runs, gesture: gesture, path: track.gesturePath(dominant), kind: record.kind)
        }.value
        if !Task.isCancelled { phase = .done(record, comparison) }
    }

    private func listen(_ kind: SoundKind) {
        isTyping = false
        // Accepts a decimal comma. Anything outside a metronome's range is ignored.
        let given = Double(setting.replacingOccurrences(of: ",", with: ".")).flatMap { (20...400).contains($0) ? $0 : nil }
        phase = .listening(0)
        task = Task {
            do {
                let update: @Sendable (Double) -> Void = { fraction in
                    Task { @MainActor in
                        if case .listening(let shown) = phase, fraction - shown >= 0.02 { phase = .listening(fraction) }
                    }
                }
                let runs: [PulseRun]
                if kind == .metronome {
                    runs = try await ClickDetector().detect(video, progress: update)
                } else {
                    let strength = try await MusicBeatDetector().strength(of: video, progress: update)
                    runs = await Task.detached(priority: .userInitiated) { MusicBeatDetector().runs(in: strength) }.value
                }
                guard !Task.isCancelled else { return }
                let record = SoundRecord(kind: kind, setting: kind == .metronome ? given : nil, runs: runs, countIn: store.sound(for: session)?.countIn ?? 0)
                store.save(record, for: session)
                await compare(record)
            } catch {
                if !Task.isCancelled { phase = .failed(error.localizedDescription) }
            }
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
        switch phase {
        case .listening, .comparing: phase = .asking
        default: break
        }
    }
}

private extension View {
    @ViewBuilder func numberKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }
}

/// What was heard and how the gesture sat against it.
struct SoundResult: View {
    let record: SoundRecord
    let comparison: SoundComparison
    let duration: Double
    let gestureTempo: Double?
    let onSelect: (Double) -> Void

    private var isMusic: Bool { record.kind != .metronome }
    private var beat: String { isMusic ? "beat of the music" : "click" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if record.runs.isEmpty, isMusic {
                Text("No clear beat found in the music").font(.headline)
                Text("Maestra doesn't guess. This is normal for slow, lyrical, rubato or quiet music. If the beat is clear to you, try the music louder, or the speaker closer to the phone.")
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if record.runs.isEmpty {
                Text("No clear metronome heard").font(.headline)
                Text("Maestra only reports a pulse it can hear clearly for at least \(ClickDetector().minimumClicks) even clicks. Try the metronome louder, or closer to the phone.")
                    .foregroundStyle(Theme.secondary)
            } else {
                tempos
                if comparison.isUnclear {
                    Text("Too unclear to call early or late").font(.headline)
                    Text("The beats Maestra found don't pair up reliably with the \(isMusic ? "music" : "clicks"). This happens when beats move mostly sideways, or when the gesture is around half a beat from the \(beat), where early and late look the same.")
                        .font(.subheadline).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let relation { Text(relation).font(.subheadline) }
                if !comparison.points.isEmpty {
                    chart("Tempo, in beats per minute", tempoChart)
                    chart(comparison.usesBarPattern ? "How your timing moved" : "Your gesture against the sound", gapChart)
                    gaps
                }
                changes
                heard
            }
            Text("An observation, not a score. \(isMusic ? "This is new, and has not been tested on a real conducting video yet." : "It has been tested on only one real recording so far.") A small, steady gap is normal: video frames, the distance to the speaker and where you feel the beat all add to it. Differences under about \(comparison.usesBarPattern ? 100 : Int((comparison.smallestReported * 1000).rounded())) milliseconds are not reported.")
                .font(.footnote).foregroundStyle(Theme.secondary)
        }
    }

    // MARK: Words

    private var tempos: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(isMusic ? "Music" : "Metronome heard", comparison.steadyTempo.map { bpm($0, digits: 1) } ?? comparison.tempoRange.map { "\(bpm($0.lowerBound)) to \(bpm($0.upperBound))" } ?? "–")
            if let setting = record.setting { row("Metronome setting you gave", bpm(setting)) }
            row("Your gesture, estimated separately", gestureTempo.map { bpm($0) } ?? "No steady tempo")
            if let recounted { Text(recounted).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true) }
            if let check { Text(check).font(.footnote).foregroundStyle(Theme.secondary) }
        }
    }

    private var recounted: String? {
        guard let count = comparison.recounted.first else { return nil }
        let words = [2: "two", 3: "three", 4: "four"][abs(count)] ?? "\(abs(count))"
        return (count > 0 ? "Maestra heard \(words) beats of music for each beat you conducted" : "Maestra heard one beat of music for every \(words) you conducted")
            + (comparison.recounted.count > 1 ? " in places" : "") + ", and counted them your way. That is a difference in counting, not in tempo."
    }

    private var check: String? {
        guard let setting = record.setting, let heard = comparison.steadyTempo else { return nil }
        let ratio = heard / setting
        if abs(ratio - 1) <= 0.01 { return "What Maestra heard matches the setting." }
        for (value, name) in [(2.0, "double"), (0.5, "half")] where abs(ratio / value - 1) <= 0.02 {
            return "Maestra heard \(name) the setting. The metronome may be clicking \(name == "double" ? "twice for each beat" : "on every second beat")."
        }
        return "What Maestra heard doesn't match the setting, so treat the rest with caution."
    }

    private var relation: String? {
        switch comparison.relation {
        case .same: return nil
        case .clicksPerBeat(let count): return "You conducted one beat for every \(count) \(isMusic ? "beats of the music" : "clicks"). That is a difference in counting, not in tempo."
        case .beatsPerClick(let count): return "You conducted \(count) beats for every \(beat). That is a difference in counting, not in tempo."
        case .unrelated: return "The beats found in your gesture don't line up with the \(isMusic ? "music" : "clicks") well enough to compare them."
        }
    }

    @ViewBuilder private var gaps: some View {
        VStack(alignment: .leading, spacing: 8) {
            if comparison.usesBarPattern {
                Text("Single beats were hard to separate here, so Maestra followed the shape of each whole bar. It shows how your timing changed against the \(isMusic ? "music" : "click"), not exactly where your beat sat.")
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let usual = comparison.usualGap {
                Text(abs(usual) < comparison.smallestReported
                     ? "Your gesture was usually together with the \(isMusic ? "music" : "click"), as closely as Maestra can tell."
                     : "Your gesture usually came about \(milliseconds(usual)) \(usual < 0 ? "before" : "after") the \(beat).")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if comparison.moments.isEmpty {
                Text("Your timing stayed steady throughout.").foregroundStyle(Theme.secondary)
            } else {
                Text("Where your timing changed").font(.headline).padding(.top, 4)
                ForEach(comparison.moments, id: \.start) { moment in
                    play(moment.start, title(moment), detail(moment))
                }
            }
        }
        .font(.subheadline)
    }

    private func title(_ moment: SoundComparison.Moment) -> String {
        if moment.isHalfway { return "About half a beat from your usual timing" }
        return "\(moment.change < 0 ? "Earlier" : "Later") than usual, by up to \(milliseconds(moment.change))"
    }

    private func detail(_ moment: SoundComparison.Moment) -> String {
        let time = "\(clock(moment.start)) to \(clock(moment.end))"
        if moment.isHalfway { return time + ". This far out, early and late sound the same." }
        if let beats = moment.beats, abs(beats) >= 0.85 { return time + ". That is about \(abs(beats) < 1.5 ? "a whole beat" : "\(Int(abs(beats).rounded())) beats")." }
        return time
    }

    @ViewBuilder private var changes: some View {
        if !comparison.changes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tempo changes in the sound").font(.headline)
                ForEach(comparison.changes, id: \.time) { change in
                    play(change.time, "\(bpm(change.from)) to \(bpm(change.to))", reaction(change))
                }
            }
            .font(.subheadline)
        }
    }

    private func reaction(_ change: SoundComparison.TempoChange) -> String {
        guard comparison.usualGap != nil else { return "At \(clock(change.time))" }
        guard let beats = change.beatsToSettle else { return "At \(clock(change.time)). Maestra couldn't tell when you were together again." }
        return "At \(clock(change.time)). " + (beats <= 1 ? "You moved with it, within about a beat." : "You were together again after about \(beats) beats.")
    }

    private var heard: some View {
        Text((isMusic ? "The beat was clear from " : "Clear clicks heard: ") + record.runs.map { "\(clock($0.start)) to \(clock($0.end))" }.joined(separator: ", ")
             + "." + (isMusic && clearShare > 0.9 ? "" : " Nothing is reported for the rest\(isMusic ? ", where the beat was too unclear" : "")."))
            .font(.footnote).foregroundStyle(Theme.secondary)
    }

    private var clearShare: Double { record.runs.reduce(0) { $0 + $1.end - $1.start } / max(duration, 1) }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) { Text(title); Spacer(); Text(value).monospacedDigit() }.accessibilityElement(children: .combine)
    }

    private func play(_ time: Double, _ title: String, _ detail: String) -> some View {
        Button { onSelect(max(0, time - 2)) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.footnote).foregroundStyle(Theme.secondary)
                }
                Spacer()
                Image(systemName: "play.circle").foregroundStyle(Theme.gold)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Plays the video from just before this")
    }

    private func bpm(_ value: Double, digits: Int = 0) -> String { value.formatted(.number.precision(.fractionLength(0...digits))) }
    /// Rounded to 10, because finer steps would claim more than is known.
    private func milliseconds(_ seconds: Double) -> String { "\(Int((abs(seconds) * 100).rounded()) * 10) ms" }

    // MARK: Charts

    private struct Mark: Identifiable {
        let id: Int
        /// Separate stretches are drawn as separate lines.
        let part: Int
        let point: SoundComparison.Point
    }

    private var marks: [Mark] {
        var part = 0
        return comparison.points.enumerated().map { i, point in
            if i > 0, point.time - comparison.points[i - 1].time > 4 * 60 / point.soundTempo { part += 1 }
            return Mark(id: i, part: part, point: point)
        }
    }

    private func chart(_ title: String, _ content: some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            content.frame(height: 150)
            Text("Tap to play from there").font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private var tempoChart: some View {
        let values = comparison.points.flatMap { [$0.soundTempo, $0.gestureTempo] }
        let low = (values.min() ?? 60) - 5, high = (values.max() ?? 120) + 5
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 16) {
                key("Your gesture", Theme.dominant)
                key("Sound", Theme.sound)
            }
            Chart(marks) { mark in
                LineMark(x: .value("Time", mark.point.time), y: .value("Tempo", mark.point.soundTempo), series: .value("Line", "Sound \(mark.part)"))
                    .foregroundStyle(Theme.sound)
                LineMark(x: .value("Time", mark.point.time), y: .value("Tempo", mark.point.gestureTempo), series: .value("Line", "Gesture \(mark.part)"))
                    .foregroundStyle(Theme.dominant)
            }
            .chartYScale(domain: low...high)
            .timeAxis()
            .tapToPlay(onSelect)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tempo of the gesture and the sound over time")
    }

    private var gapChart: some View {
        let reach = max(150, (comparison.points.map { abs($0.gap) }.max() ?? 0) * 1200)
        return Chart {
            RuleMark(y: .value("Together", 0)).foregroundStyle(Theme.secondary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(marks) { mark in
                LineMark(x: .value("Time", mark.point.time), y: .value("Milliseconds after the sound", mark.point.gap * 1000), series: .value("Part", mark.part))
                    .foregroundStyle(Theme.dominant)
            }
        }
        .chartYScale(domain: -reach...reach)
        .chartYAxis {
            AxisMarks(values: [-reach * 0.7, 0, reach * 0.7]) { value in
                AxisValueLabel {
                    let number = value.as(Double.self) ?? 0
                    Text(number == 0 ? (comparison.usesBarPattern ? "Usual" : "Together") : "\(Int((abs(number) / 10).rounded()) * 10) ms \(comparison.usesBarPattern ? (number < 0 ? "earlier" : "later") : (number < 0 ? "before" : "after"))").foregroundStyle(Theme.secondary)
                }
            }
        }
        .timeAxis()
        .tapToPlay(onSelect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gap between gesture and sound over time. The changes are listed below.")
    }

    private func key(_ title: String, _ colour: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1).fill(colour).frame(width: 16, height: 3)
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}

private extension View {
    func timeAxis() -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisValueLabel { Text(clock(value.as(Double.self) ?? 0)).foregroundStyle(Theme.secondary) }
            }
        }
    }

    func tapToPlay(_ onSelect: @escaping (Double) -> Void) -> some View {
        chartOverlay { chart in
            GeometryReader { space in
                Rectangle().fill(.clear).contentShape(Rectangle()).onTapGesture { place in
                    guard let plot = chart.plotFrame else { return }
                    if let time: Double = chart.value(atX: place.x - space[plot].origin.x) { onSelect(max(0, time)) }
                }
            }
        }
    }
}
