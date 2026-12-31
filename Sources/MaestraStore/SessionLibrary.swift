import Foundation
import MaestraMotion
import MaestraRubric
import MaestraSound

/// One analysed video kept on the device.
public struct Session: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public let dominant: Side
    public let duration: Double
    let videoFile: String
    /// Recorded in the app, so there may be no other copy. Missing in older sessions.
    public var wasRecordedHere: Bool?
    /// When a copy was saved to Photos, or the conductor said there was one.
    public var copiedAt: Date?

    /// Maestra may hold the only copy of this video.
    public var needsCopy: Bool { wasRecordedHere == true && copiedAt == nil }
}

/// Saved sessions, one folder each: the original video, the raw tracking and a small description.
/// Results are recalculated from the tracking when opened, so older sessions gain from later improvements.
public struct SessionLibrary: Sendable {
    let root: URL

    public init(root: URL) { self.root = root }

    /// Creates the folder, keeps it out of iCloud and computer backups, and clears any half-saved session.
    public func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        var folder = root, values = URLResourceValues()
        values.isExcludedFromBackup = true // recordings may show students
        try folder.setResourceValues(values)
        for item in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        where item.lastPathComponent.hasPrefix(Self.unfinished) {
            try files.removeItem(at: item)
        }
    }

    /// Newest first. A folder that cannot be read is skipped, never deleted.
    public func sessions() throws -> [Session] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .compactMap { folder in
                guard let data = try? Data(contentsOf: folder.appendingPathComponent(Self.description)) else { return nil }
                return try? JSONDecoder().decode(Session.self, from: data)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Moves the video into the library. Nothing appears in the library unless every part was saved.
    public func add(video: URL, track: MotionTrack, name: String, dominant: Side, wasRecordedHere: Bool = false, date: Date = Date()) throws -> Session {
        let files = FileManager.default
        let session = Session(id: UUID(), name: name, createdAt: date, dominant: dominant,
                              duration: track.frames.last?.time ?? 0,
                              videoFile: "video.\(video.pathExtension.isEmpty ? "mov" : video.pathExtension)",
                              wasRecordedHere: wasRecordedHere ? true : nil)
        let draft = root.appendingPathComponent(Self.unfinished + session.id.uuidString)
        do {
            try files.createDirectory(at: draft, withIntermediateDirectories: true)
            try JSONEncoder().encode(track).write(to: draft.appendingPathComponent(Self.tracking))
            try JSONEncoder().encode(session).write(to: draft.appendingPathComponent(Self.description))
            try files.moveItem(at: video, to: draft.appendingPathComponent(session.videoFile))
            try files.moveItem(at: draft, to: folder(session))
        } catch {
            try? files.removeItem(at: draft)
            throw error
        }
        return session
    }

    /// Returns the session unchanged if the new name is blank.
    public func rename(_ session: Session, to name: String) throws -> Session {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return session }
        var renamed = session
        renamed.name = trimmed
        try JSONEncoder().encode(renamed).write(to: folder(session).appendingPathComponent(Self.description), options: .atomic)
        return renamed
    }

    /// Notes that the video now exists outside Maestra too.
    public func markCopied(_ session: Session, date: Date = Date()) throws -> Session {
        var copied = session
        copied.copiedAt = date
        try JSONEncoder().encode(copied).write(to: folder(session).appendingPathComponent(Self.description), options: .atomic)
        return copied
    }

    public func delete(_ session: Session) throws {
        try FileManager.default.removeItem(at: folder(session))
    }

    public func track(for session: Session) throws -> MotionTrack {
        try JSONDecoder().decode(MotionTrack.self, from: Data(contentsOf: folder(session).appendingPathComponent(Self.tracking)))
    }

    /// Replaces the tracking after following the saved video again. The old tracking stays if this fails.
    public func save(_ track: MotionTrack, for session: Session) throws {
        try JSONEncoder().encode(track).write(to: folder(session).appendingPathComponent(Self.tracking), options: .atomic)
    }

    /// Nil when the session has not been scored. A file that exists but cannot be read is an error, so it is never overwritten unseen.
    public func assessment(for session: Session) throws -> Assessment? {
        let file = folder(session).appendingPathComponent(Self.scores)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(Assessment.self, from: Data(contentsOf: file))
    }

    public func save(_ assessment: Assessment, for session: Session) throws {
        try JSONEncoder().encode(assessment).write(to: folder(session).appendingPathComponent(Self.scores), options: .atomic)
    }

    /// Nil when the sound has not been analysed.
    public func sound(for session: Session) throws -> SoundRecord? {
        let file = folder(session).appendingPathComponent(Self.sound)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(SoundRecord.self, from: Data(contentsOf: file))
    }

    public func save(_ sound: SoundRecord, for session: Session) throws {
        try JSONEncoder().encode(sound).write(to: folder(session).appendingPathComponent(Self.sound), options: .atomic)
    }

    public func videoURL(for session: Session) -> URL { folder(session).appendingPathComponent(session.videoFile) }

    /// Bytes used by the session on this device.
    public func size(of session: Session) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(session), includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private static let unfinished = "unfinished-"
    private static let description = "session.json"
    private static let tracking = "tracking.json"
    private static let sound = "sound.json"
    private static let scores = "assessment.json"

    private func folder(_ session: Session) -> URL { root.appendingPathComponent(session.id.uuidString) }
}
