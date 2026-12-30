import Foundation
import MaestraMotion
import MaestraRubric
@testable import MaestraSound
import Testing
@testable import MaestraStore

@Suite struct DiagnosticTests {
    private let zone = TimeZone(identifier: "UTC")!
    private let date = Date(timeIntervalSince1970: 1_798_639_532) // 2026-12-30 14:05:32 UTC

    /// SIMULATED: a wrist bouncing at 80 beats a minute, with a click on each low point.
    private var track: MotionTrack {
        MotionTrack(width: 1920, height: 1080, frames: (0..<1200).map { i in
            let time = Double(i) / 30
            return FrameSample(time: time, leftWrist: nil,
                               rightWrist: .init(x: 0.5, y: 0.5 + 0.1 * cos(2 * .pi * time / 0.75), confidence: 0.9), shoulderWidth: 300)
        })
    }

    private func diagnostic(scores: Assessment? = nil) -> Diagnostic {
        let onsets = (1..<52).map { ClickDetector.Onset(time: Double($0) * 0.75, salience: 0.9) } + [.init(time: 39.5, salience: 0.12)]
        return Diagnostic(app: .init(version: "0.7.1", build: "9", device: "iPhone", system: "iOS"),
                          video: .init(duration: 40, width: 1920, height: 1080, frameRate: 30, hasSound: true), dominant: .right, track: track,
                          soundRecord: SoundRecord(kind: .metronome, setting: 80, runs: ClickDetector().runs(from: onsets)),
                          onsets: onsets, note: " Late at 0:20 \n", assessment: scores, date: date)
    }

    @Test func fileIsNamedAfterTheSessionAndTime() {
        func name(_ session: String) -> String { Diagnostic.fileName(for: session, date: date, timeZone: zone) }
        #expect(name("Spring concert") == "Spring concert 2026-12-30 14-05-32.maestra.json")
        #expect(name("Take 1/2: slow") == "Take 1-2- slow 2026-12-30 14-05-32.maestra.json")
        #expect(name("../..") == "Session 2026-12-30 14-05-32.maestra.json")
        #expect(name("") == "Session 2026-12-30 14-05-32.maestra.json")
        #expect(name("Été 🎵") == "Été 🎵 2026-12-30 14-05-32.maestra.json")
        #expect(name(String(repeating: "👩‍👩‍👧", count: 100)).utf8.count < 255)
    }

    @Test func survivesSavingAndGivesTheSameResults() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("diagnostic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try diagnostic().write(to: folder, sessionName: "Private name")
        #expect(url.lastPathComponent.hasPrefix("Private name 20"))
        let opened = try Diagnostic.read(url), again = opened.recalculated()
        #expect(opened.exported == date && opened.note == "Late at 0:20" && opened.frames.count == 1200)
        #expect(again == opened.results && again.beats.count > 45 && again.usualGap != nil)
        let tempo = try #require(again.metronomeTempo)
        #expect(abs(tempo - 80) < 0.1)
        // The name belongs in the file name only.
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("Private name"))
    }

    @Test func musicIsWorkedOutAgainFromTheFile() throws {
        // A new sound every 0.75 s in every band.
        let band = (0..<4000).map { Float($0 % 75 == 50 ? 5 : 0) }
        let strength = MusicBeatDetector.Strength(start: 0, rate: 100, bands: [band, band, band])
        let record = SoundRecord(kind: .recordedMusic, setting: nil, runs: MusicBeatDetector().runs(in: strength))
        let file = Diagnostic(app: .init(version: "0.10", build: "1", device: "iPhone", system: "iOS"),
                              video: .init(duration: 40, width: 1920, height: 1080, frameRate: 30, hasSound: true), dominant: .right, track: track,
                              soundRecord: record, onsets: [], strength: strength, date: date)
        #expect(try abs(#require(file.results.metronomeTempo) - 80) < 0.5)
        #expect(file.recalculated() == file.results)
    }

    @Test func opensFilesFromVersionsWithFewerResults() throws {
        let encoder = JSONEncoder()
        var file = try #require(JSONSerialization.jsonObject(with: encoder.encode(diagnostic())) as? [String: Any])
        var results = try #require(file["results"] as? [String: Any])
        for key in ["gapIsUnclear", "moments", "usualGap", "variation"] { results[key] = nil }
        file["results"] = results
        file["somethingNew"] = 1
        let opened = try JSONDecoder().decode(Diagnostic.self, from: JSONSerialization.data(withJSONObject: file))
        #expect(opened.results.usualGap == nil && opened.recalculated().usualGap != nil)
    }

    @Test func scoresAreLeftOutUnlessGiven() throws {
        var scores = Assessment()
        scores.update(.beat) { $0.note = "My private note" }
        func text(_ item: Diagnostic) throws -> String { String(decoding: try JSONEncoder().encode(item), as: UTF8.self) }
        #expect(try !text(diagnostic()).contains("assessment"))
        #expect(try text(diagnostic(scores: scores)).contains("My private note"))
    }
}
