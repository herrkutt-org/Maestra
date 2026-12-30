import Foundation
import MaestraMotion
import MaestraStore

/// The saved sessions shown in the app.
@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var sessions: [Session] = []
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
