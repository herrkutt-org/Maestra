import CoreGraphics
import Foundation
import Testing
@testable import MaestraMotion

@Suite struct ReviewTests {
    private let timeline = ReviewTimeline(frames: (0..<10).map { Double($0) / 30 }, beats: [0.1, 0.21])

    @Test func stepsThroughEveryFrameAndBack() {
        var time = 0.0, visited = [0.0]
        while let next = timeline.frame(after: time) { time = next; visited.append(next) }
        #expect(visited == timeline.frames)
        while let previous = timeline.frame(before: time) { time = previous; visited.removeLast() }
        #expect(visited == [0.0] && time == 0)
    }

    @Test func steppingBackMidFrameGoesToThePreviousFrame() {
        #expect(timeline.frame(before: 5.4 / 30) == 4.0 / 30)
    }

    @Test func beatsAreFoundOnEitherSide() {
        #expect(timeline.beat(after: 0) == 0.1 && timeline.beat(after: 0.1) == 0.21 && timeline.beat(after: 0.21) == nil)
        #expect(timeline.beat(before: 0.21) == 0.1 && timeline.beat(before: 0.1) == nil)
    }

    /// Counts pixels close to a colour in a rendered overlay.
    private func pixels(_ style: OverlayStyle, like target: (Int, Int, Int)) throws -> Int {
        let frames = (0..<30).map { (i: Int) -> FrameSample in
            let y = 0.3 + Double(i) / 100
            return FrameSample(time: Double(i) / 30, leftWrist: TrackedPoint(x: 0.7, y: y, confidence: 1),
                               rightWrist: TrackedPoint(x: 0.3, y: y, confidence: 1), shoulderWidth: 100)
        }
        let renderer = OverlayRenderer(track: MotionTrack(width: 400, height: 400, frames: frames), style: style,
                                       beats: [Beat(time: 0.9, x: 0.5, y: 0.2)])
        let image = try #require(renderer.image(at: 0.96, size: CGSize(width: 400, height: 400)))
        let data = try #require(image.dataProvider?.data as Data?)
        let wanted: [Int] = [target.0, target.1, target.2]
        var count = 0
        for start in stride(from: 0, to: data.count - 3, by: 4) {
            let matches = (0..<3).allSatisfy { (channel: Int) -> Bool in
                let value = Int(data[start + channel])
                return abs(value - wanted[channel]) < 12
            }
            if matches { count += 1 }
        }
        return count
    }

    @Test func layersCanBeTurnedOffSeparately() throws {
        let blue = (26, 158, 255), purple = (184, 92, 255)
        var style = OverlayStyle()
        style.showsLegend = false
        #expect(try pixels(style, like: blue) > 20 && pixels(style, like: purple) > 20)
        style.showsDominant = false
        #expect(try pixels(style, like: blue) == 0 && pixels(style, like: purple) > 20)
        style.showsNonDominant = false
        style.showsBeats = false
        #expect(try pixels(style, like: purple) == 0)
    }
}
