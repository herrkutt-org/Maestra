import Foundation
import Testing
@testable import MaestraRubric

@Suite struct RubricTests {
    private func assessment(_ answers: [Competency.ID: Assessment.Answer]) -> Assessment {
        var assessment = Assessment()
        for (id, answer) in answers { assessment.update(id) { $0.answer = answer } }
        return assessment
    }

    private func all(_ level: Level) -> [Competency.ID: Assessment.Answer] {
        Dictionary(uniqueKeysWithValues: Competency.ID.allCases.map { ($0, .level(level)) })
    }

    @Test func rubricIsComplete() {
        #expect(Set(Rubric.categories.map(\.id)) == Set(Competency.ID.allCases) && Rubric.categories.count == 12)
        #expect(Rubric.categories.reduce(0) { $0 + $1.weight } == 100)
        for category in Rubric.categories {
            #expect(category.descriptions.count == Level.allCases.count)
            #expect(Set(category.descriptions).count == Level.allCases.count)
            #expect(!category.sources.isEmpty && category.sources.allSatisfy { Rubric.source($0) != nil })
            #expect(!Exercise.matching(category.id).isEmpty, "\(category.title) has no exercise")
        }
        #expect(Set(Exercise.all.map(\.id)).count == Exercise.all.count)
        #expect(Rubric.sources.allSatisfy { URL(string: $0.link) != nil })
    }

    @Test(arguments: Level.allCases) func sameLevelEverywhereGivesThatLevel(level: Level) {
        let result = assessment(all(level)).result
        #expect(result.overall == Int(level.points) && result.overallLevel == level)
        #expect(abs(result.coverage - 1) < 1e-9)
    }

    @Test func weightsCount() {
        var answers = all(.proficient)
        answers[.beat] = .level(.priority) // 12% × 25 points lower = 3
        #expect(assessment(answers).result.overall == 82)
        answers[.beat] = .level(.proficient)
        answers[.face] = .level(.priority) // 5% × 25 = 1.25
        #expect(assessment(answers).result.overall == 84)
    }

    @Test func unobservedCategoriesAreLeftOutAndTheRestRescaled() throws {
        var answers = all(.distinguished)
        answers[.eyeContact] = .notObserved
        answers[.face] = .notObserved
        let result = assessment(answers).result
        #expect(result.overall == 95 && abs(result.coverage - 0.9) < 1e-9)
        #expect(abs(result.lines.reduce(0) { $0 + $1.share } - 1) < 1e-9)
        let beat = try #require(result.lines.first { $0.id == .beat })
        #expect(abs(beat.share - 12.0 / 90) < 1e-9)
    }

    @Test func tooLittleEvidenceGivesNoOverall() {
        // 12 + 12 + 10 + 10 + 8 = 52% of the weighting, then 60% with preparation.
        var answers: [Competency.ID: Assessment.Answer] = [:]
        for id in [Competency.ID.beat, .tempo, .independence, .expression, .dynamics] { answers[id] = .level(.proficient) }
        #expect(assessment(answers).result.overall == nil && assessment(answers).result.overallLevel == nil)
        answers[.preparation] = .level(.proficient)
        #expect(assessment(answers).result.overall == 85)
        #expect(assessment([:]).result.overall == nil && assessment([:]).result.lines.isEmpty)
    }

    @Test func prioritiesFavourTheMostToGain() {
        var answers = all(.distinguished)
        answers[.face] = .level(.priority)       // 35 × 5 = 175
        answers[.beat] = .level(.developing)     // 20 × 12 = 240
        answers[.phrasing] = .level(.proficient) // 10 × 10 = 100
        answers[.economy] = .level(.proficient)  // 10 × 6 = 60
        let result = assessment(answers).result
        #expect(result.priorities.map(\.id) == [.beat, .face, .phrasing])
        #expect(result.strengths.map(\.id) == [.tempo, .independence, .expression])
    }

    @Test func nothingIsBothAStrengthAndAPriority() {
        let result = assessment(all(.proficient)).result
        #expect(result.priorities.count == 3 && result.strengths.count == 3)
        #expect(Set(result.priorities.map(\.id)).isDisjoint(with: result.strengths.map(\.id)))
    }

    @Test func noFalseStrengthsOrPriorities() {
        #expect(assessment(all(.developing)).result.strengths.isEmpty)
        #expect(assessment(all(.distinguished)).result.priorities.isEmpty)
    }

    @Test func remembersWhichDescriptionsWereUsed() throws {
        let current = assessment([.beat: .level(.proficient)])
        #expect(!current.usesEarlierDescriptions)
        let text = try #require(String(data: JSONEncoder().encode(current), encoding: .utf8))
        let old = text.replacingOccurrences(of: "\"rubricVersion\":\(Rubric.version)", with: "\"rubricVersion\":1")
        var opened = try JSONDecoder().decode(Assessment.self, from: Data(old.utf8))
        #expect(opened.usesEarlierDescriptions && opened[.beat].answer == .level(.proficient))
        opened.update(.face) { $0.answer = .notObserved }
        #expect(opened.usesEarlierDescriptions)
    }

    @Test func survivesSavingAndUnknownCategories() throws {
        var original = assessment([.beat: .level(.proficient), .face: .notObserved])
        original.update(.beat) { $0.note = "Bar 12"; $0.moments = [3.5, 20] }
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(Assessment.self, from: data) == original)
        let text = try #require(String(data: data, encoding: .utf8))
        let newer = text.replacingOccurrences(of: "\"face\"", with: "\"somethingNew\"")
        let reopened = try JSONDecoder().decode(Assessment.self, from: Data(newer.utf8))
        #expect(reopened[.beat].note == "Bar 12" && reopened[.face].answer == nil)
    }

    @Test func clearingAnEntryLeavesNothingBehind() {
        var value = assessment([.beat: .level(.proficient)])
        #expect(value.unanswered.count == 11 && !value.isEmpty)
        value.update(.beat) { $0.answer = nil }
        #expect(value.isEmpty && value.unanswered.count == 12)
    }
}
