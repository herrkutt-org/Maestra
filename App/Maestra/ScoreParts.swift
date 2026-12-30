import MaestraRubric
import MaestraStore
import SwiftUI

extension Level {
    var colour: Color {
        switch self {
        case .distinguished: return Theme.emerald
        case .proficient: return Theme.gold
        case .developing: return Theme.orange
        case .priority: return Theme.red
        }
    }
}

/// A coloured dot beside text, so colour is never the only signal.
struct LevelLabel: View {
    let level: Level
    var text: String?

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(level.colour).frame(width: 10, height: 10).accessibilityHidden(true)
            Text(text ?? level.title)
        }
    }
}

/// On the session screen: starts, continues or shows the self-assessment.
struct ScoreCard: View {
    let session: Session
    let onScore: () -> Void
    let onResult: () -> Void
    @EnvironmentObject private var store: SessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Self-assessment").font(.system(.title3, design: .serif))
            if store.unreadableScores.contains(session.id) {
                Text("The scores saved for this session could not be read, so they have been left untouched.").foregroundStyle(Theme.secondary)
            } else if let assessment = store.assessments[session.id], !assessment.isEmpty {
                let left = assessment.unanswered.count
                OverallView(result: assessment.result)
                if left > 0 { Text("\(left) of \(Rubric.categories.count) categories still to score.").foregroundStyle(Theme.secondary) }
                Button(left > 0 ? "Continue scoring" : "Change scores", action: onScore).frame(minHeight: 44)
                Button("See results and exercises", action: onResult).frame(minHeight: 44)
            } else {
                Text("Score your own conducting in 12 categories while you watch. You can stop and carry on later.")
                    .foregroundStyle(Theme.secondary)
                Button(action: onScore) {
                    Text("Start scoring").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Theme.background)
            }
        }
        .card()
    }
}

/// The overall figure, with how much of the rubric it covers.
struct OverallView: View {
    let result: AssessmentResult

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let overall = result.overall, let level = result.overallLevel {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(overall)%").font(.system(size: 44, weight: .semibold, design: .serif)).foregroundStyle(Theme.gold)
                    LevelLabel(level: level).font(.headline)
                }
            } else {
                Text("No overall score yet").font(.headline)
            }
            Text(coverage).font(.footnote).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var coverage: String {
        let covered = "Scored by you: \(result.lines.count) of \(Rubric.categories.count) categories, \(Int((result.coverage * 100).rounded()))% of the full weighting."
        guard result.overall == nil else { return covered }
        return covered + " An overall score needs at least \(Int(AssessmentResult.minimumCoverage * 100))%."
    }
}
