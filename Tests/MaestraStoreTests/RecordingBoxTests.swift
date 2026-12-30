import Foundation
import MaestraMotion
import Testing
@testable import MaestraStore

@Suite struct RecordingBoxTests {
    private func box() throws -> RecordingBox {
        let box = RecordingBox(root: FileManager.default.temporaryDirectory.appendingPathComponent("box-\(UUID().uuidString)"))
        try box.prepare()
        return box
    }

    @Test func keepsARecordingUntilItIsRemoved() throws {
        let box = try box(), older = Recording(dominant: .left, tempo: 80, countIn: 4, date: Date(timeIntervalSince1970: 100))
        let newer = Recording(dominant: .right, tempo: nil, countIn: 0, date: Date(timeIntervalSince1970: 200))
        for recording in [older, newer] { try Data("video".utf8).write(to: box.begin(recording)) }
        // Opening the app again must not clear anything.
        try box.prepare()
        #expect(try box.waiting() == [newer, older])
        try box.remove(newer)
        #expect(try box.waiting() == [older])
        #expect(!FileManager.default.fileExists(atPath: box.video(for: newer).path))
    }

    @Test func movingTheVideoIntoASessionEndsTheWait() throws {
        let box = try box(), recording = Recording(dominant: .right, tempo: 80, countIn: 4)
        try Data("video".utf8).write(to: box.begin(recording))
        let library = SessionLibrary(root: box.root.appendingPathComponent("sessions"))
        try library.prepare()
        let session = try library.add(video: box.video(for: recording), track: MotionTrack(width: 1, height: 1, frames: []),
                                      name: "A", dominant: .right, wasRecordedHere: true)
        #expect(try box.waiting().isEmpty)
        try box.remove(recording)
        #expect(FileManager.default.fileExists(atPath: library.videoURL(for: session).path))
        #expect(try library.sessions().first?.wasRecordedHere == true)
        // The reminder to save a copy stays until there is one, also after the session is renamed.
        let saved = try #require(try library.sessions().first)
        #expect(saved.needsCopy)
        _ = try library.rename(try library.markCopied(saved), to: "B")
        #expect(try library.sessions().first?.needsCopy == false && library.sessions().first?.name == "B")
    }

    @Test func aRecordingThatNeverStartedIsNotListed() throws {
        let box = try box()
        _ = try box.begin(Recording(dominant: .right, tempo: nil, countIn: 0))
        #expect(try box.waiting().isEmpty)
    }
}
