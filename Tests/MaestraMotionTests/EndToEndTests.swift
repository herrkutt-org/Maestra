import AVFoundation
import Foundation
import SyntheticConductor
import Testing
@testable import MaestraMotion

/// Runs real Apple Vision detection on a simulated clip and measures the error against the truth.
@Suite struct EndToEndTests {
    /// Vision on GitHub's virtual Macs finds no body in about 1 in 8 frames of a clip that a real Mac tracks
    /// completely (same file, checked 2026-12-29). Accuracy limits are the same everywhere.
    static let minimumCoverage = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == nil ? 0.9 : 0.7

    @Test(arguments: [false, true])
    func tracksBothHandsAndExportsAnOverlay(storedUpsideDown: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("maestra-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clip = folder.appendingPathComponent("clip.mp4")
        let conductor = SyntheticConductor(duration: 2, storedUpsideDown: storedUpsideDown)
        try await conductor.write(to: clip)

        let track = try await VideoTracker().track(clip)
        #expect(track.frames.count == 60)
        for side in Side.allCases {
            let hand = track.trajectory(side)
            let errors = hand.segments.joined().map { p -> Double in
                let truth = conductor.wrists(at: p.time)
                let t = side == .left ? truth.left : truth.right
                return hypot(p.x * track.width - t.x, p.y * track.height - t.y) / SyntheticConductor.shoulderWidth
            }.sorted()
            try #require(!errors.isEmpty, "\(side) hand was never tracked")
            let median = errors[errors.count / 2], p95 = errors[Int(Double(errors.count - 1) * 0.95)]
            print(String(format: "ACCURACY %@: coverage %.0f%%, median error %.3f, 95th percentile %.3f shoulder widths",
                         side.rawValue, hand.coverage * 100, median, p95))
            #expect(hand.coverage > Self.minimumCoverage)
            #expect(median < 0.15)
        }

        // The figure never moves its shoulders or hips, whose places are known.
        let bodies = track.frames.compactMap(\.body).filter { $0.leftShoulder != nil && $0.rightShoulder != nil && $0.leftHip != nil }
        #expect(Double(bodies.count) > Self.minimumCoverage * 60)
        let shoulder = try #require(bodies.first?.rightShoulder)
        #expect(hypot(shoulder.x * track.width - 568, shoulder.y * track.height - 238) < 0.3 * SyntheticConductor.shoulderWidth)

        let output = folder.appendingPathComponent("overlay.mp4")
        try await OverlayRenderer(track: track).export(video: clip, to: output)
        let duration = try await AVURLAsset(url: output).load(.duration).seconds
        #expect(abs(duration - 2) < 0.1)

        // The exported picture must be upright, with the figure still where it was.
        let again = try await VideoTracker().track(output)
        #expect(again.width == track.width && again.height == track.height)
        let before = try #require(track.right.segments.first?.first)
        let after = try #require(again.right.segments.first?.first)
        #expect(hypot(before.x - after.x, before.y - after.y) < 0.05)
    }
}
