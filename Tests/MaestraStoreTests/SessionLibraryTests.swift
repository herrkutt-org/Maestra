import Foundation
import MaestraMotion
import MaestraRubric
import MaestraSound
import Testing
@testable import MaestraStore

@Suite struct SessionLibraryTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("library-\(UUID().uuidString)")
    private let track = MotionTrack(width: 1080, height: 1920, frames: (0..<30).map {
        FrameSample(time: Double($0) / 30, leftWrist: nil, rightWrist: .init(x: 0.5, y: 0.5, confidence: 0.9), shoulderWidth: 200)
    })

    private func library() throws -> SessionLibrary {
        let library = SessionLibrary(root: root)
        try library.prepare()
        return library
    }

    private func video() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        try Data(repeating: 7, count: 5000).write(to: url)
        return url
    }

    @Test func savedSessionSurvivesReopening() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try video()
        let saved = try library().add(video: source, track: track, name: "First", dominant: .left)
        let reopened = try library()
        #expect(try reopened.sessions() == [saved])
        #expect(saved.dominant == .left && abs(saved.duration - 29.0 / 30) < 1e-9)
        #expect(try reopened.track(for: saved).right.segments == track.right.segments)
        #expect(try Data(contentsOf: reopened.videoURL(for: saved)).count == 5000)
        #expect(reopened.size(of: saved) > 5000)
        #expect(!FileManager.default.fileExists(atPath: source.path))
    }

    @Test func trackingCanBeReplacedWithoutTouchingTheRest() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        let session = try library.add(video: video(), track: track, name: "Older", dominant: .right)
        #expect(try library.track(for: session).frames.allSatisfy { $0.body == nil })
        var frames = track.frames
        for i in frames.indices { frames[i].body = BodyPoints(nose: .init(x: 0.5, y: 0.2, confidence: 0.8)) }
        try library.save(MotionTrack(width: 1080, height: 1920, frames: frames), for: session)
        #expect(try library.track(for: session).frames.map(\.body) == frames.map(\.body))
        #expect(try library.sessions() == [session])
        #expect(try Data(contentsOf: library.videoURL(for: session)).count == 5000)
    }

    @Test func newestComesFirst() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        for (name, age) in [("old", 100.0), ("new", 0), ("middle", 50)] {
            _ = try library.add(video: video(), track: track, name: name, dominant: .right, date: Date(timeIntervalSince1970: 1000 - age))
        }
        #expect(try library.sessions().map(\.name) == ["new", "middle", "old"])
    }

    @Test func renameIsKeptAndBlankIsIgnored() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        let session = try library.add(video: video(), track: track, name: "Before", dominant: .right)
        let renamed = try library.rename(session, to: "  Holst, take 2 ")
        #expect(try library.rename(renamed, to: "   ").name == "Holst, take 2")
        #expect(try library.sessions().map(\.name) == ["Holst, take 2"])
    }

    @Test func deleteRemovesOnlyThatSession() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        let first = try library.add(video: video(), track: track, name: "Keep", dominant: .right)
        let second = try library.add(video: video(), track: track, name: "Remove", dominant: .right)
        try library.delete(second)
        #expect(try library.sessions() == [first])
        #expect(!FileManager.default.fileExists(atPath: library.videoURL(for: second).path))
    }

    @Test func failedSaveLeavesNothingBehind() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        #expect(throws: (any Error).self) {
            try library.add(video: URL(fileURLWithPath: "/nowhere/missing.mov"), track: track, name: "Broken", dominant: .right)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test func interruptedSaveIsClearedButUnreadableSessionIsKept() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try library()
        let half = root.appendingPathComponent("unfinished-1"), unreadable = root.appendingPathComponent("damaged")
        for folder in [half, unreadable] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        try Data("not json".utf8).write(to: unreadable.appendingPathComponent("session.json"))
        #expect(try library().sessions().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: half.path))
        #expect(FileManager.default.fileExists(atPath: unreadable.path))
    }

    @Test func assessmentIsKeptWithItsSession() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        let session = try library.add(video: video(), track: track, name: "Scored", dominant: .right)
        #expect(try library.assessment(for: session) == nil)
        var assessment = Assessment(date: Date(timeIntervalSince1970: 0))
        assessment.update(.beat) { $0.answer = .level(.proficient) }
        try library.save(assessment, for: session)
        let renamed = try library.rename(session, to: "Renamed")
        #expect(try library.assessment(for: renamed) == assessment)
        try Data("damaged".utf8).write(to: root.appendingPathComponent("\(session.id.uuidString)/assessment.json"))
        #expect(throws: (any Error).self) { try library.assessment(for: session) }
    }

    @Test func soundTimesAreKeptWithTheirSession() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try library()
        let session = try library.add(video: video(), track: track, name: "Heard", dominant: .right)
        #expect(try library.sound(for: session) == nil)
        let record = SoundRecord(kind: .metronome, setting: 80, runs: [PulseRun(clicks: [.init(time: 0.5, index: 0), .init(time: 1.25, index: 1)])])
        try library.save(record, for: session)
        #expect(try library.sound(for: session) == record && record.isCurrent)
    }

    @Test func libraryIsKeptOutOfBackups() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try library()
        #expect(try URL(fileURLWithPath: root.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
}
