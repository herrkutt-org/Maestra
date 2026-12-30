import MaestraRubric
import MaestraStore
import SwiftUI

/// The finished self-assessment: overall result, strengths, what to work on and every category.
struct ResultView: View {
    let session: Session
    let onPlay: (Double) -> Void
    @EnvironmentObject private var store: SessionStore

    var body: some View {
        let assessment = store.assessments[session.id] ?? Assessment()
        let result = assessment.result
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(session.name).font(.system(.title2, design: .serif).weight(.semibold))
                OverallView(result: result).card()
                if assessment.usesEarlierDescriptions {
                    Text("Maestra's score descriptions have been refined since you began scoring this video. Your scores are unchanged, but compare them with newer ones carefully.")
                        .font(.footnote).foregroundStyle(Theme.secondary)
                }
                if !result.strengths.isEmpty { strengths(result.strengths) }
                if !result.priorities.isEmpty { priorities(result.priorities) }
                categories(assessment, result)
                about
            }
            .padding(20)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .navigationTitle("Results")
    }

    private func strengths(_ lines: [AssessmentResult.Line]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Strengths").font(.system(.title3, design: .serif))
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 4) {
                    Text(line.category.title).font(.headline)
                    LevelLabel(level: line.level).font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }

    private func priorities(_ lines: [AssessmentResult.Line]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Work on next").font(.system(.title3, design: .serif))
            Text("Where a better score would lift your overall result most.").font(.footnote).foregroundStyle(Theme.secondary)
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 8) {
                    Text(line.category.title).font(.headline)
                    LevelLabel(level: line.level).font(.subheadline)
                    ForEach(Exercise.matching(line.id)) { ExerciseRow(exercise: $0) }
                }
                .padding(.top, 4)
            }
        }
        .card()
    }

    private func categories(_ assessment: Assessment, _ result: AssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("All categories").font(.system(.title3, design: .serif))
            if result.coverage < 0.999 && !result.lines.isEmpty {
                Text("Some categories are left out, so the others count for more.").font(.footnote).foregroundStyle(Theme.secondary)
            }
            ForEach(Rubric.categories) { category in
                let entry = assessment[category.id]
                let line = result.lines.first { $0.id == category.id }
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.title).font(.headline)
                    if let line {
                        LevelLabel(level: line.level, text: "\(line.level.title) (\(line.level.range))").font(.subheadline)
                    } else {
                        Text(entry.answer == .notObserved ? "Couldn't tell from this video" : "Not scored yet").font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    Text(weight(category, line)).font(.footnote).foregroundStyle(Theme.secondary)
                    if !entry.note.isEmpty { Text(entry.note).font(.subheadline) }
                    ForEach(entry.moments, id: \.self) { time in
                        Button { onPlay(time) } label: { Label("Play from \(clock(time))", systemImage: "play.circle").frame(minHeight: 44) }
                    }
                }
            }
        }
        .card()
    }

    private func weight(_ category: Competency, _ line: AssessmentResult.Line?) -> String {
        guard let line else { return "Weight \(category.weight)%, left out" }
        let share = Int((line.share * 100).rounded())
        return share == category.weight ? "Weight \(category.weight)%" : "Weight \(category.weight)%, counted as \(share)%"
    }

    private var about: some View {
        DisclosureGroup("About this score") {
            VStack(alignment: .leading, spacing: 10) {
                Text("These are your own judgements, not measurements. Each level counts as one figure: 95, 85, 75 or 60. A difference of a few percent means little.")
                Text("The categories and weights are Maestra's. The descriptions are informed by the sources below, none of which has reviewed or endorsed them.")
                ForEach(Rubric.sources) { source in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(source.full)
                        if let url = URL(string: source.link) { Link("Open source", destination: url).frame(minHeight: 36) }
                    }
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
        .card()
    }
}

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(exercise.steps.enumerated()), id: \.offset) { number, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(number + 1).").monospacedDigit().foregroundStyle(Theme.gold)
                        Text(step)
                    }
                }
                Text(exercise.origin).font(.footnote).foregroundStyle(Theme.secondary)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        } label: {
            Text("\(exercise.title) · \(exercise.minutes) min").frame(minHeight: 44)
        }
    }
}

/// Every exercise, grouped by category.
struct PracticeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Practice").font(.system(.largeTitle, design: .serif).weight(.semibold))
                Text("Stop if anything hurts.").font(.footnote).foregroundStyle(Theme.secondary)
                ForEach(Rubric.categories) { category in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(category.title).font(.system(.title3, design: .serif))
                        ForEach(Exercise.matching(category.id)) { ExerciseRow(exercise: $0) }
                    }
                    .card()
                }
            }
            .padding(20)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
    }
}
