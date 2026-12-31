import MaestraMotion
import MaestraRubric
import MaestraStore
import SwiftUI

/// Scores one category at a time with the video in view. Every change is saved as it is made.
struct ScoringView: View {
    let session: Session
    let analysis: SessionAnalysis
    @ObservedObject var review: ReviewPlayer
    @EnvironmentObject private var store: SessionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var index = 0
    @FocusState private var isWriting: Bool

    private var category: Competency { Rubric.categories[index] }
    private var entry: Assessment.Entry { (store.assessments[session.id] ?? Assessment())[category.id] }
    private var isLast: Bool { index == Rubric.categories.count - 1 }

    var body: some View {
        GeometryReader { space in
            // Not judged from the space available, which shrinks when the keyboard opens.
            if verticalSize == .compact {
                HStack(spacing: 0) {
                    ScrollView { video(maxHeight: space.size.height * 0.6).padding(16) }
                        .frame(width: space.size.width * 0.45)
                    form
                }
            } else {
                VStack(spacing: 0) {
                    // Out of the way while typing, so the note stays visible above the keyboard.
                    if !isWriting { video(maxHeight: space.size.height * 0.28).padding(.horizontal, 20).padding(.bottom, 8) }
                    form
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .navigationTitle("\(index + 1) of \(Rubric.categories.count)")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isWriting = false }
            }
        }
        .onAppear {
            let unanswered = (store.assessments[session.id] ?? Assessment()).unanswered.first?.id
            index = Rubric.categories.firstIndex { $0.id == unanswered } ?? 0
        }
        .onDisappear { review.pause() }
    }

    private func video(maxHeight: Double) -> some View {
        VStack(spacing: 8) {
            ReviewPicture(review: review, track: analysis.track, beats: analysis.beats.beats, maxHeight: maxHeight)
            ReviewControls(review: review)
        }
    }

    private var form: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(category.title).font(.system(.title2, design: .serif).weight(.semibold))
                        Text(category.lookFor).foregroundStyle(Theme.secondary)
                    }
                    .id("top")
                    if let measured { observation(measured) }
                    ForEach(Level.allCases, id: \.self) { level in
                        choice(.level(level), title: level.title, detail: category.description(of: level), colour: level.colour)
                    }
                    choice(.notObserved, title: "Can't tell from this video", detail: "Left out of your overall score.", colour: Theme.resting)
                    moments
                    note
                    basis
                    navigation(scroll)
                }
                .padding(20)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func choice(_ answer: Assessment.Answer, title: String, detail: String, colour: Color) -> some View {
        let isChosen = entry.answer == answer
        return Button {
            change { $0.answer = isChosen ? nil : answer }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(colour)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isChosen ? colour : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }

    /// What Maestra measured that bears on this category. It never sets the score.
    private var measured: String? {
        switch category.id {
        case .beat:
            guard let spread = analysis.pattern.spread, let rebound = analysis.pattern.rebound else { return nil }
            func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(2))) }
            let bar = analysis.pattern.beatsPerBar.map { $0 == 1 ? " The movement repeated every beat." : " The movement repeated every \($0) beats." } ?? " No regularly repeating pattern was found."
            return "The middle half of your beats landed within \(number(spread)) shoulder widths of height, and your hand usually rose \(number(rebound)) after a beat.\(bar) Maestra can't tell how clear a beat looks to a player."
        case .tempo:
            guard let tempo = analysis.beats.tempo, let variation = analysis.beats.variation else { return nil }
            return "About \(Int(tempo.rounded())) beats per minute, with beat spacing typically varying by \(percent(variation)). Part of that comes from the shape of the pattern."
        case .independence:
            guard !analysis.hands.spans.isEmpty else { return nil }
            return "Your non-dominant hand was mirroring for \(percent(analysis.hands.fraction(.mirroring))), independent for \(percent(analysis.hands.fraction(.independent))) and resting for \(percent(analysis.hands.fraction(.resting))) of the time compared."
        case .posture:
            let posture = analysis.posture
            guard !posture.points.isEmpty else { return nil }
            return "One shoulder was higher than usual for \(percent(posture.fraction(.leftShoulderHigher, .rightShoulderHigher))) of the time, and you leaned more than usual for \(percent(posture.fraction(.leanLeft, .leanRight))). A habit that lasts the whole video won't show here."
        case .eyeContact:
            guard analysis.posture.points.contains(where: { $0.headDrop != nil }) else { return nil }
            return "Your head was lowered for \(percent(analysis.posture.fraction(.headLowered))) of the time. Maestra can't see where your eyes are looking."
        case .dynamics:
            guard let sizes else { return nil }
            return "\(sizes) Compare the changes with the loud and soft passages in the music. Maestra doesn't know what the score asks for."
        case .economy:
            guard let sizes else { return nil }
            return "\(sizes) A large gesture isn't wasteful if the music asks for it. Maestra can't tell whether a movement had a purpose."
        default:
            return nil
        }
    }

    /// Moments the conductor marked in another category.
    private func marked(_ id: Competency.ID) -> [Double] { (store.assessments[session.id] ?? Assessment())[id].moments.sorted() }

    @ViewBuilder private var headMoments: some View {
        let posture = analysis.posture, preparations = marked(.preparation), cues = marked(.cueing)
        HeadMoments(title: "Head going into a start", posture: posture, times: analysis.starts) { review.play(from: $0) }
        HeadMoments(title: "Before your marked preparation", posture: posture, times: preparations) { review.play(from: $0) }
        HeadMoments(title: "Before your marked cue", posture: posture, times: cues) { review.play(from: $0) }
        if preparations.isEmpty && cues.isEmpty {
            Text("Mark moments under Preparatory gestures and Cueing, and Maestra will check here whether your head was up going into them.")
                .foregroundStyle(Theme.secondary)
        }
    }

    private var sizes: String? {
        guard let range = analysis.size.range else { return nil }
        func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
        let changes = analysis.size.moments.isEmpty ? " It stayed close to its usual size throughout." : ""
        return "Your dominant hand's gesture ranged from \(number(range.lowerBound)) to \(number(range.upperBound)) shoulder widths, corner to corner.\(changes)"
    }

    private var showsSizes: Bool { category.id == .dynamics || category.id == .economy }

    private func observation(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Maestra's estimate", systemImage: "waveform.path").font(.subheadline.weight(.semibold))
            Text(text).font(.subheadline)
            if category.id == .beat { PatternChanges(pattern: analysis.pattern) { review.play(from: $0) }.font(.subheadline) }
            if showsSizes { SizeMoments(size: analysis.size) { review.play(from: $0) }.font(.subheadline) }
            if category.id == .eyeContact { headMoments.font(.subheadline) }
            Text("Experimental. It doesn't affect your score.").font(.footnote).foregroundStyle(Theme.secondary)
        }
        .card()
    }

    private var moments: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Moments that show it").font(.headline)
            ForEach(entry.moments, id: \.self) { time in
                HStack {
                    Button { review.play(from: time) } label: {
                        Label(clock(time), systemImage: "play.circle").monospacedDigit().frame(minHeight: 44)
                    }
                    .accessibilityLabel("Play from \(clock(time))")
                    Spacer()
                    Button { change { $0.moments.removeAll { $0 == time } } } label: {
                        Image(systemName: "xmark.circle").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Remove moment at \(clock(time))")
                }
            }
            Button {
                let now = review.liveTime
                change { entry in
                    guard !entry.moments.contains(where: { abs($0 - now) < 0.5 }) else { return }
                    entry.moments = (entry.moments + [now]).sorted()
                }
            } label: {
                Label("Mark this moment in the video", systemImage: "bookmark").frame(minHeight: 44)
            }
        }
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Note").font(.headline)
            TextField("Optional", text: Binding(get: { entry.note }, set: { text in change { $0.note = text } }), axis: .vertical)
                .lineLimit(2...6)
                .focused($isWriting)
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var basis: some View {
        DisclosureGroup("Where these descriptions come from") {
            VStack(alignment: .leading, spacing: 10) {
                Text(category.basis)
                ForEach(category.sources.compactMap(Rubric.source)) { source in
                    if let url = URL(string: source.link) { Link(source.short, destination: url).frame(minHeight: 36) }
                }
                Text("The wording is Maestra's own. None of these sources has reviewed or endorsed it.").foregroundStyle(Theme.secondary)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
    }

    private func navigation(_ scroll: ScrollViewProxy) -> some View {
        HStack {
            Button("Previous") { move(-1, scroll) }.disabled(index == 0)
            Spacer()
            Button(isLast ? "Finish" : "Next") { isLast ? dismiss() : move(1, scroll) }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Theme.background)
        }
        .frame(minHeight: 44)
    }

    private func move(_ step: Int, _ scroll: ScrollViewProxy) {
        isWriting = false
        index += step
        scroll.scrollTo("top", anchor: .top)
    }

    private func change(_ edit: (inout Assessment.Entry) -> Void) {
        store.score(session) { $0.update(category.id, edit) }
    }

}
