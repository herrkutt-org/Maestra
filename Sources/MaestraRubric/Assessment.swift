import Foundation

/// A conductor's own scores for one session.
public struct Assessment: Codable, Equatable, Sendable {
    public enum Answer: Codable, Equatable, Sendable {
        case level(Level)
        /// The video doesn't show enough to judge. Left out of the overall result.
        case notObserved
    }

    public struct Entry: Codable, Equatable, Sendable {
        public var answer: Answer?
        public var note = ""
        /// Times in the video, in seconds, that support the score.
        public var moments: [Double] = []

        public init() {}
        var isEmpty: Bool { answer == nil && note.isEmpty && moments.isEmpty }
    }

    public private(set) var rubricVersion = Rubric.version
    public private(set) var updated: Date
    /// Keyed by text, so a file from a newer version with extra categories still opens.
    private var entries: [String: Entry] = [:]

    public init(date: Date = Date()) { updated = date }

    public subscript(_ id: Competency.ID) -> Entry { entries[id.rawValue] ?? Entry() }

    public mutating func update(_ id: Competency.ID, date: Date = Date(), _ change: (inout Entry) -> Void) {
        var entry = self[id]
        change(&entry)
        guard entry != self[id] else { return }
        entries[id.rawValue] = entry.isEmpty ? nil : entry
        updated = date
    }

    /// True when scoring began before the descriptions last changed.
    public var usesEarlierDescriptions: Bool { rubricVersion < Rubric.version }
    public var isEmpty: Bool { entries.isEmpty }
    public var unanswered: [Competency] { Rubric.categories.filter { self[$0.id].answer == nil } }
    public var result: AssessmentResult { AssessmentResult(self) }
}

/// What an assessment adds up to.
public struct AssessmentResult: Sendable {
    public struct Line: Identifiable, Sendable {
        public let category: Competency
        public let level: Level
        /// This category's share of the overall result once unscored ones are left out, from 0 to 1.
        public let share: Double
        public var id: Competency.ID { category.id }
    }

    /// Below this share of the full weighting, an overall figure would pass off a partial assessment as a full one.
    public static let minimumCoverage = 0.6

    /// Scored categories, in rubric order.
    public let lines: [Line]
    /// Share of the full weighting that was scored, from 0 to 1.
    public let coverage: Double

    init(_ assessment: Assessment) {
        let scored = Rubric.categories.compactMap { category -> (Competency, Level)? in
            guard case .level(let level)? = assessment[category.id].answer else { return nil }
            return (category, level)
        }
        let total = Double(scored.reduce(0) { $0 + $1.0.weight })
        lines = scored.map { Line(category: $0.0, level: $0.1, share: Double($0.0.weight) / total) }
        coverage = total / Double(Rubric.categories.reduce(0) { $0 + $1.weight })
    }

    /// Weighted average in whole percent, or nil when too little was scored.
    public var overall: Int? {
        guard coverage >= Self.minimumCoverage else { return nil }
        return Int(lines.reduce(0) { $0 + $1.level.points * $1.share }.rounded())
    }

    public var overallLevel: Level? { overall.map { Level(percent: Double($0)) } }

    /// Up to three categories at Proficient or above, best first and then by weight. Never one that is also a priority.
    public var strengths: [Line] {
        let working = Set(priorities.map(\.id))
        return Array(ranked(lines.filter { $0.level.points >= Level.proficient.points && !working.contains($0.id) }) { $0.level.points > $1.level.points }.prefix(3))
    }

    /// Up to three categories with the most to gain: distance from the top level multiplied by weight.
    public var priorities: [Line] {
        func gain(_ line: Line) -> Double { (Level.distinguished.points - line.level.points) * Double(line.category.weight) }
        return Array(ranked(lines.filter { $0.level != .distinguished }) { gain($0) > gain($1) }.prefix(3))
    }

    /// Sorts by the given order, then by weight, then by rubric order, so results never shuffle.
    private func ranked(_ lines: [Line], by before: (Line, Line) -> Bool) -> [Line] {
        lines.enumerated().sorted { a, b in
            if before(a.element, b.element) { return true }
            if before(b.element, a.element) { return false }
            if a.element.category.weight != b.element.category.weight { return a.element.category.weight > b.element.category.weight }
            return a.offset < b.offset
        }.map(\.element)
    }
}
