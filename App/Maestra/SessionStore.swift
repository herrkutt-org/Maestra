import Foundation
import MaestraMotion
import MaestraRubric
import MaestraSound
import MaestraStore

/// The saved sessions shown in the app.
@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var sessions: [Session] = []
    @Published private(set) var assessments: [UUID: Assessment] = [:]
    /// Sessions whose scores exist but could not be read. They are never overwritten.
    @Published private(set) var unreadableScores: Set<UUID> = []
    @Published var problem: String?
    let library: SessionLibrary

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        library = SessionLibrary(root: support.appendingPathComponent("Sessions", isDirectory: true))
        Self.clearTemporaryVideos()
        attempt {
            try library.prepare()
            sessions = try library.sessions()
        }
        for session in sessions {
            do { assessments[session.id] = try library.assessment(for: session) } catch { unreadableScores.insert(session.id) }
        }
    }

    func session(_ id: UUID) -> Session? { sessions.first { $0.id == id } }

    func insert(_ session: Session) { sessions.insert(session, at: 0) }

    func rename(_ session: Session, to name: String) {
        attempt {
            let renamed = try library.rename(session, to: name)
            if let index = sessions.firstIndex(where: { $0.id == session.id }) { sessions[index] = renamed }
        }
    }

    func delete(_ session: Session) {
        attempt {
            try library.delete(session)
            sessions.removeAll { $0.id == session.id }
            assessments[session.id] = nil
        }
    }

    /// Nil if the sound hasn't been analysed, or the file can't be read. It can always be worked out again from the video.
    func sound(for session: Session) -> SoundRecord? { (try? library.sound(for: session)) ?? nil }

    func save(_ sound: SoundRecord, for session: Session) { attempt { try library.save(sound, for: session) } }

    /// Changes the scores for a session and saves them at once.
    func score(_ session: Session, _ change: (inout Assessment) -> Void) {
        guard !unreadableScores.contains(session.id) else { return }
        var assessment = assessments[session.id] ?? Assessment()
        change(&assessment)
        guard assessment != assessments[session.id] else { return }
        attempt {
            try library.save(assessment, for: session)
            assessments[session.id] = assessment
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }

    /// Removes this app's own leftover imports and exports from an earlier run.
    private static func clearTemporaryVideos() {
        let files = FileManager.default
        let items = (try? files.contentsOfDirectory(at: files.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for item in items where ["import-", "export-", "trace-"].contains(where: item.lastPathComponent.hasPrefix) {
            try? files.removeItem(at: item)
        }
    }
}
