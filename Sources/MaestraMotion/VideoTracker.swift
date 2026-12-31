import AVFoundation
import Foundation
import ImageIO
import Vision

public enum MotionError: LocalizedError {
    case noVideoTrack
    case unreadable(String)
    case exportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noVideoTrack: return "This file has no video track."
        case .unreadable(let why): return "The video could not be read: \(why)"
        case .exportFailed(let why): return "The overlay video could not be written: \(why)"
        }
    }
}

/// Runs Apple Vision body-pose detection over a recorded video. Entirely on-device.
public struct VideoTracker {
    public init() {}

    /// `progress` receives 0...1 and is called off the main thread.
    public func track(_ url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> MotionTrack {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw MotionError.noVideoTrack
        }
        let (naturalSize, transform) = try await track.load(.naturalSize, .preferredTransform)
        let duration = try await asset.load(.duration).seconds
        let orientation = Self.orientation(for: transform)
        let upright = CGRect(origin: .zero, size: naturalSize).applying(transform).size
        let size = CGSize(width: abs(upright.width), height: abs(upright.height))

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        // Reading and detecting both wait for the system. On Swift's shared threads several at once could block
        // every thread there is, so this gets its own.
        let job = Job(reader: reader, output: output, orientation: orientation, size: size, duration: duration)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue(label: "maestra.tracking", qos: .userInitiated).async {
                    continuation.resume(with: Result { try job.run(progress: progress) })
                }
            }
        } onCancel: {
            reader.cancelReading()
        }
    }

    /// Used by one queue at a time, so it is safe to hand over.
    private struct Job: @unchecked Sendable {
        let reader: AVAssetReader
        let output: AVAssetReaderTrackOutput
        let orientation: CGImagePropertyOrientation
        let size: CGSize
        let duration: Double

        func run(progress: (@Sendable (Double) -> Void)?) throws -> MotionTrack {
            guard reader.startReading() else { throw failure }
            var frames: [FrameSample] = []
            var selector = ConductorSelector()
            while let buffer = output.copyNextSampleBuffer() {
                if reader.status == .cancelled { break }
                guard CMSampleBufferGetImageBuffer(buffer) != nil else { continue }
                let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                let frame = try autoreleasepool {
                    try VideoTracker.detect(in: buffer, orientation: orientation, size: size, time: time, selector: &selector)
                }
                frames.append(frame)
                if duration > 0 { progress?(min(time / duration, 1)) }
            }
            if reader.status == .failed || reader.status == .cancelled { throw failure }
            return MotionTrack(width: size.width, height: size.height, frames: frames)
        }

        private var failure: Error {
            reader.status == .cancelled ? CancellationError() : MotionError.unreadable(reader.error?.localizedDescription ?? "unknown error")
        }
    }

    private static func detect(
        in buffer: CMSampleBuffer, orientation: CGImagePropertyOrientation, size: CGSize,
        time: Double, selector: inout ConductorSelector
    ) throws -> FrameSample {
        let request = VNDetectHumanBodyPoseRequest()
        try VNImageRequestHandler(cmSampleBuffer: buffer, orientation: orientation).perform([request])

        typealias Joints = [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]
        let bodies: [(joints: Joints, candidate: ConductorSelector.Candidate)] = (request.results ?? []).compactMap {
            guard let joints = try? $0.recognizedPoints(.all).filter({ $0.value.confidence >= 0.1 }),
                  joints.count >= 4 else { return nil }
            // Size and centre ignore the arms: they move constantly while conducting.
            let arms: Set<VNHumanBodyPoseObservation.JointName> = [.leftWrist, .rightWrist, .leftElbow, .rightElbow]
            let steady = joints.filter { !arms.contains($0.key) }.values
            guard steady.count >= 2 else { return nil }
            let xs = steady.map { $0.location.x * size.width }
            let ys = steady.map { (1 - $0.location.y) * size.height }
            let anchor = joints[.neck].map { CGPoint(x: $0.location.x * size.width, y: (1 - $0.location.y) * size.height) }
                ?? CGPoint(x: xs.reduce(0, +) / Double(xs.count), y: ys.reduce(0, +) / Double(ys.count))
            return (joints, .init(centre: anchor, size: hypot(xs.max()! - xs.min()!, ys.max()! - ys.min()!)))
        }
        guard let index = selector.select(from: bodies.map(\.candidate), at: time) else {
            return FrameSample(time: time, leftWrist: nil, rightWrist: nil, shoulderWidth: nil)
        }
        let joints = bodies[index].joints
        func point(_ name: VNHumanBodyPoseObservation.JointName) -> TrackedPoint? {
            joints[name].map { TrackedPoint(x: $0.location.x, y: 1 - $0.location.y, confidence: Double($0.confidence)) }
        }
        var shoulderWidth: Double?
        if let l = point(.leftShoulder), let r = point(.rightShoulder), min(l.confidence, r.confidence) >= 0.3 {
            shoulderWidth = hypot((l.x - r.x) * size.width, (l.y - r.y) * size.height)
        }
        // Posture is measured in whole pixels at best, so five decimals lose nothing and halve the file.
        func short(_ name: VNHumanBodyPoseObservation.JointName) -> TrackedPoint? {
            point(name).map { p in
                func round5(_ v: Double) -> Double { (v * 100_000).rounded() / 100_000 }
                return TrackedPoint(x: round5(p.x), y: round5(p.y), confidence: (p.confidence * 100).rounded() / 100)
            }
        }
        let body = BodyPoints(nose: short(.nose), leftEar: short(.leftEar), rightEar: short(.rightEar), leftShoulder: short(.leftShoulder),
                              rightShoulder: short(.rightShoulder), leftHip: short(.leftHip), rightHip: short(.rightHip))
        return FrameSample(time: time, leftWrist: point(.leftWrist), rightWrist: point(.rightWrist), shoulderWidth: shoulderWidth, body: body)
    }

    /// iPhones store rotation as metadata; Vision needs it stated explicitly.
    static func orientation(for t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a.rounded(), t.b.rounded(), t.c.rounded(), t.d.rounded()) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        case (-1, 0, 0, 1): return .upMirrored
        case (1, 0, 0, -1): return .downMirrored
        default: return .up
        }
    }
}
