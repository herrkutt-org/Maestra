import Foundation
import MaestraMotion

/// A video recorded in the app that has not been analysed yet.
public struct Recording: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let dominant: Side
    /// The metronome that kept playing, if there was one.
    public var tempo: Int?
    /// Beats of count-in at the start of the video.
    public var countIn: Int

    public init(dominant: Side, tempo: Int?, countIn: Int, date: Date = Date()) {
        id = UUID()
        createdAt = date
        self.dominant = dominant
        self.tempo = tempo
        self.countIn = countIn
    }
}

/// Holds new recordings until they are saved as sessions. Each one is the only copy, so nothing here is removed automatically.
public struct RecordingBox: Sendable {
    let root: URL

    public init(root: URL) { self.root = root }

    public func prepare() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var folder = root, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    /// Notes the details first, so a recording that is cut short can still be found. Returns where to put the video.
    public func begin(_ recording: Recording) throws -> URL {
        try JSONEncoder().encode(recording).write(to: details(recording), options: .atomic)
        return video(for: recording)
    }

    /// Newest first. Only recordings that have a video.
    public func waiting() throws -> [Recording] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Recording.self, from: Data(contentsOf: $0)) }
            .filter { FileManager.default.fileExists(atPath: video(for: $0).path) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func video(for recording: Recording) -> URL { root.appendingPathComponent(recording.id.uuidString + ".mov") }

    /// Deletes the recording, or clears its details once the video has been moved away.
    public func remove(_ recording: Recording) throws {
        for file in [video(for: recording), details(recording)] where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }

    private func details(_ recording: Recording) -> URL { root.appendingPathComponent(recording.id.uuidString + ".json") }
}
