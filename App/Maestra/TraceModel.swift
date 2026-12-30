import CoreTransferable
import Foundation
import MaestraMotion
import PhotosUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// A video copied out of the photo library into the app's temporary folder.
struct ImportedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("import-\(UUID().uuidString)")
                .appendingPathExtension(received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return ImportedVideo(url: copy)
        }
    }
}

struct TraceResult {
    let video: URL
    let style: OverlayStyle
    let dominantCoverage: Double
    let nonDominantCoverage: Double
    let beats: BeatAnalysis
    let hands: HandRelationship
    let duration: Double
}

@MainActor
final class TraceModel: ObservableObject {
    enum Phase {
        case ready
        case working(String, progress: Double?)
        case finished(TraceResult)
        case failed(String)
    }

    @Published private(set) var phase = Phase.ready
    private var task: Task<Void, Never>?

    func start(_ item: PhotosPickerItem, dominant: Side) {
        task?.cancel()
        clearResult()
        phase = .working("Opening video", progress: nil)
        task = Task { await run(item, dominant: dominant) }
    }

    func reset() {
        task?.cancel()
        clearResult()
        phase = .ready
    }

    private func run(_ item: PhotosPickerItem, dominant: Side) async {
        keepAwake(true)
        defer { keepAwake(false) }
        var output: URL?
        do {
            guard let source = try await item.loadTransferable(type: ImportedVideo.self)?.url else {
                throw MotionError.unreadable("it could not be opened from Photos")
            }
            defer { try? FileManager.default.removeItem(at: source) }
            try Task.checkCancellation()

            phase = .working("Following your hands", progress: 0)
            let track = try await VideoTracker().track(source) { @Sendable [weak self] fraction in
                Task { @MainActor in self?.update(fraction) }
            }
            guard !track.left.segments.isEmpty || !track.right.segments.isEmpty else {
                phase = .failed("No hands could be followed in this video. Check that the conductor's upper body is clearly visible.")
                return
            }
            phase = .working("Drawing the traces", progress: nil)
            let style = OverlayStyle(dominant: dominant)
            let beats = BeatDetector().analyse(track, hand: dominant)
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("trace-\(UUID().uuidString).mp4")
            output = destination
            try await OverlayRenderer(track: track, style: style, beats: beats.beats).export(video: source, to: destination)
            try Task.checkCancellation()
            phase = .finished(TraceResult(
                video: destination, style: style,
                dominantCoverage: track.trajectory(dominant).coverage,
                nonDominantCoverage: track.trajectory(dominant.opposite).coverage,
                beats: beats,
                hands: HandComparator().analyse(track, dominant: dominant),
                duration: track.frames.last?.time ?? 0))
        } catch {
            if let output { try? FileManager.default.removeItem(at: output) }
            // A cancelled run must not overwrite whatever replaced it.
            if !Task.isCancelled { phase = .failed(error.localizedDescription) }
        }
    }

    private func update(_ fraction: Double) {
        guard case .working(let label, let shown?) = phase, fraction - shown >= 0.01 else { return }
        phase = .working(label, progress: fraction)
    }

    private func clearResult() {
        if case .finished(let result) = phase { try? FileManager.default.removeItem(at: result.video) }
    }

    private func keepAwake(_ on: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = on
        #endif
    }
}
