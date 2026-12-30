import CoreTransferable
import Foundation
import MaestraMotion
import MaestraSound
import MaestraStore
import PhotosUI
import SwiftUI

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

/// Imports a video, follows the hands and saves the result as a session.
@MainActor
final class ImportModel: ObservableObject {
    enum Phase {
        case ready
        case working(String, progress: Double?)
        case failed(String)
    }

    @Published private(set) var phase = Phase.ready
    private var task: Task<Void, Never>?

    func start(_ item: PhotosPickerItem, dominant: Side, store: SessionStore, onSaved: @escaping (Session) -> Void) {
        task?.cancel()
        phase = .working("Opening video", progress: nil)
        task = Task {
            await run(store: store, onSaved: onSaved) {
                guard let source = try await item.loadTransferable(type: ImportedVideo.self)?.url else {
                    throw MotionError.unreadable("it could not be opened from Photos")
                }
                return Source(video: source, dominant: dominant, date: Date(), recording: nil)
            }
        }
    }

    /// Analyses a video recorded in the app. It stays in the box until it is saved as a session.
    func start(_ recording: Recording, store: SessionStore, onSaved: @escaping (Session) -> Void) {
        task?.cancel()
        phase = .working("Opening video", progress: nil)
        task = Task {
            await run(store: store, onSaved: onSaved) {
                Source(video: store.box.video(for: recording), dominant: recording.dominant, date: recording.createdAt, recording: recording)
            }
        }
    }

    private struct Source {
        let video: URL
        let dominant: Side
        let date: Date
        /// Nil for a copy from Photos, which can be thrown away.
        let recording: Recording?
    }

    func reset() {
        task?.cancel()
        phase = .ready
    }

    private func run(store: SessionStore, onSaved: (Session) -> Void, open: () async throws -> Source) async {
        Device.keepAwake(true)
        defer { Device.keepAwake(false) }
        do {
            let opened = try await open(), source = opened.video, recording = opened.recording, dominant = opened.dominant
            defer { if recording == nil { try? FileManager.default.removeItem(at: source) } } // already moved away if saving worked
            try Task.checkCancellation()

            phase = .working("Following your hands", progress: 0)
            let track = try await VideoTracker().track(source) { @Sendable [weak self] fraction in
                Task { @MainActor in self?.update(fraction) }
            }
            guard !track.left.segments.isEmpty || !track.right.segments.isEmpty else {
                phase = .failed("No hands could be followed in this video. Check that the conductor's upper body is clearly visible.")
                return
            }
            try Task.checkCancellation()
            var sound: SoundRecord?
            if let recording, let tempo = recording.tempo {
                phase = .working("Listening to the metronome", progress: nil)
                // If this fails, the session can still be compared later.
                let runs = try? await ClickDetector().detect(source)
                sound = runs.map { SoundRecord(kind: .metronome, setting: Double(tempo), runs: $0, countIn: recording.countIn) }
                try Task.checkCancellation()
            }
            phase = .working("Saving", progress: nil)
            let library = store.library
            let name = opened.date.formatted(date: .abbreviated, time: .shortened)
            let session = try await Task.detached { try library.add(video: source, track: track, name: name, dominant: dominant, wasRecordedHere: recording != nil, date: opened.date) }.value
            if let sound { store.save(sound, for: session) }
            if let recording { store.remove(recording) }
            store.insert(session)
            guard !Task.isCancelled else { return }
            phase = .ready
            onSaved(session)
        } catch {
            // A cancelled run must not overwrite whatever replaced it.
            if !Task.isCancelled { phase = .failed(error.localizedDescription) }
        }
    }

    private func update(_ fraction: Double) {
        guard case .working(let label, let shown?) = phase, fraction - shown >= 0.01 else { return }
        phase = .working(label, progress: fraction)
    }
}
