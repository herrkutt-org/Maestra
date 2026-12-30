import Foundation

/// Finds the neighbouring frame or beat when stepping through a video.
public struct ReviewTimeline: Sendable {
    public let frames: [Double]
    public let beats: [Double]
    public var duration: Double { frames.last ?? 0 }

    /// Less than half a frame at 240 fps, so a time read back from the player still matches its frame.
    private let tolerance = 0.002

    public init(frames: [Double], beats: [Double]) {
        self.frames = frames
        self.beats = beats
    }

    public init(track: MotionTrack, beats: [Beat]) {
        self.init(frames: track.frames.map(\.time), beats: beats.map(\.time))
    }

    public func frame(after time: Double) -> Double? { frames.first { $0 > time + tolerance } }

    /// The frame before the one being shown at this time.
    public func frame(before time: Double) -> Double? {
        guard let shown = frames.lastIndex(where: { $0 <= time + tolerance }), shown > 0 else { return nil }
        return frames[shown - 1]
    }

    public func beat(after time: Double) -> Double? { beats.first { $0 > time + tolerance } }
    public func beat(before time: Double) -> Double? { beats.last { $0 < time - tolerance } }
}
