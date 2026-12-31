import CoreGraphics
import Foundation

/// The conductor's own left or right, not the viewer's.
public enum Side: String, Codable, CaseIterable, Sendable {
    case left, right
    public var opposite: Side { self == .left ? .right : .left }
}

/// A tracked wrist. Coordinates are fractions of the upright frame (0...1), origin top-left.
public struct TrackedPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var confidence: Double

    public init(x: Double, y: Double, confidence: Double) {
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

/// The points used to describe posture. Any that were not seen are nil.
public struct BodyPoints: Codable, Equatable, Sendable {
    public var nose: TrackedPoint?
    public var leftEar: TrackedPoint?
    public var rightEar: TrackedPoint?
    public var leftShoulder: TrackedPoint?
    public var rightShoulder: TrackedPoint?
    public var leftHip: TrackedPoint?
    public var rightHip: TrackedPoint?

    public init(nose: TrackedPoint? = nil, leftEar: TrackedPoint? = nil, rightEar: TrackedPoint? = nil, leftShoulder: TrackedPoint? = nil,
                rightShoulder: TrackedPoint? = nil, leftHip: TrackedPoint? = nil, rightHip: TrackedPoint? = nil) {
        self.nose = nose
        self.leftEar = leftEar
        self.rightEar = rightEar
        self.leftShoulder = leftShoulder
        self.rightShoulder = rightShoulder
        self.leftHip = leftHip
        self.rightHip = rightHip
    }
}

/// What was detected in one video frame. A missing wrist is nil and is never guessed.
public struct FrameSample: Codable, Sendable {
    public var time: Double
    public var leftWrist: TrackedPoint?
    public var rightWrist: TrackedPoint?
    /// Shoulder-to-shoulder distance in pixels: the body-relative unit of length.
    public var shoulderWidth: Double?
    /// Missing in sessions tracked before version 0.11.
    public var body: BodyPoints?

    public init(time: Double, leftWrist: TrackedPoint?, rightWrist: TrackedPoint?, shoulderWidth: Double?, body: BodyPoints? = nil) {
        self.body = body
        self.time = time
        self.leftWrist = leftWrist
        self.rightWrist = rightWrist
        self.shoulderWidth = shoulderWidth
    }

    public func wrist(_ side: Side) -> TrackedPoint? { side == .left ? leftWrist : rightWrist }
}

public struct TrajectoryPoint: Codable, Equatable, Sendable {
    public var time: Double
    public var x: Double
    public var y: Double

    public init(time: Double, x: Double, y: Double) {
        self.time = time
        self.x = x
        self.y = y
    }
}

/// One hand's path, split wherever tracking was lost or implausible.
public struct HandTrajectory: Codable, Sendable {
    public var side: Side
    public var segments: [[TrajectoryPoint]]
    /// Fraction of analysed frames that contributed to the path (0...1).
    public var coverage: Double
}

public struct MotionTrack: Codable, Sendable {
    /// Upright pixel size.
    public var width: Double
    public var height: Double
    /// Raw detections, kept so the path can be recomputed without re-reading the video.
    public var frames: [FrameSample]
    public var left: HandTrajectory
    public var right: HandTrajectory

    public init(width: Double, height: Double, frames: [FrameSample], settings: TrajectorySettings = .init()) {
        self.width = width
        self.height = height
        self.frames = frames
        let builder = TrajectoryBuilder(width: width, height: height, settings: settings)
        left = builder.build(.left, from: frames)
        right = builder.build(.right, from: frames)
    }

    /// The clip's median shoulder width in pixels, so one bad reading cannot distort it.
    public var shoulderWidth: Double { Self.typicalShoulderWidth(frames, height: height) }

    static func typicalShoulderWidth(_ frames: [FrameSample], height: Double) -> Double {
        let widths = frames.compactMap(\.shoulderWidth).sorted()
        return widths.isEmpty ? height * 0.2 : widths[widths.count / 2]
    }

    public func trajectory(_ side: Side) -> HandTrajectory { side == .left ? left : right }
}
