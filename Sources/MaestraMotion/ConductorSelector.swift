import CoreGraphics
import Foundation

/// Follows one person when several are in shot: starts with the largest body, then stays with it.
public struct ConductorSelector {
    public struct Candidate {
        public var centre: CGPoint
        /// Body size in pixels.
        public var size: Double
        public init(centre: CGPoint, size: Double) {
            self.centre = centre
            self.size = size
        }
    }

    private var last: (candidate: Candidate, time: Double)?
    /// After this long without the conductor, start again with the largest body.
    let reacquireAfter = 1.0

    public init() {}

    public mutating func select(from candidates: [Candidate], at time: Double) -> Int? {
        guard !candidates.isEmpty else { return nil }
        let index: Int?
        if let last, time - last.time <= reacquireAfter {
            func distance(_ c: Candidate) -> Double {
                hypot(c.centre.x - last.candidate.centre.x, c.centre.y - last.candidate.centre.y)
            }
            index = candidates.indices
                .filter { distance(candidates[$0]) <= last.candidate.size * 0.5 }
                .min { distance(candidates[$0]) < distance(candidates[$1]) }
        } else {
            index = candidates.indices.max { candidates[$0].size < candidates[$1].size }
        }
        if let index { last = (candidates[index], time) }
        return index
    }
}
