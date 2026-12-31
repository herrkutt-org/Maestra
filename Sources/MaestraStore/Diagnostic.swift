import AVFoundation
import Foundation
import MaestraMotion
import MaestraRubric
import MaestraSound

/// What Maestra detected and concluded for one session, in a file the conductor can choose to share.
/// Never holds the video, the sound or the session's name. Scores are included only when asked for.
public struct Diagnostic: Codable, Sendable {
    public static let currentFormat = 1

    public struct App: Codable, Equatable, Sendable {
        public var version: String
        public var build: String
        public var device: String
        public var system: String

        public init(version: String, build: String, device: String, system: String) {
            self.version = version
            self.build = build
            self.device = device
            self.system = system
        }
    }

    public struct Video: Codable, Equatable, Sendable {
        public var duration: Double
        public var width: Double
        public var height: Double
        public var frameRate: Double
        public var hasSound: Bool

        public static func read(_ url: URL) async throws -> Video {
            let asset = AVURLAsset(url: url)
            let tracks = try await asset.load(.tracks)
            var info = Video(duration: try await asset.load(.duration).seconds, width: 0, height: 0, frameRate: 0,
                             hasSound: tracks.contains { $0.mediaType == .audio })
            if let picture = tracks.first(where: { $0.mediaType == .video }) {
                let (size, transform, rate) = try await picture.load(.naturalSize, .preferredTransform, .nominalFrameRate)
                let upright = size.applying(transform)
                info.width = abs(upright.width)
                info.height = abs(upright.height)
                info.frameRate = Double(rate)
            }
            return info
        }
    }

    /// Plain numbers, kept apart from the types used in the calculations, so files made by older versions still open.
    /// Anything added later must be optional.
    public struct Results: Codable, Equatable, Sendable {
        public struct Moment: Codable, Equatable, Sendable {
            public var start: Double
            public var end: Double
            public var change: Double
        }

        public var beats: [Double]
        public var tempo: Double?
        public var variation: Double?
        /// Share of the measured time, from 0 to 1.
        public var mirroring: Double
        public var independent: Double
        public var resting: Double
        public var leftCoverage: Double
        public var rightCoverage: Double
        /// Nil when the sound was not compared, or had nothing clear in it. For music, its tempo.
        public var metronomeTempo: Double?
        public var usualGap: Double?
        public var gapIsUnclear: Bool?
        public var usesBarPattern: Bool?
        public var moments: [Moment]?
        /// Share of the time the head was lowered, and the usual gesture in shoulder widths. Nil if not measured, or made before 0.11.
        public var headLowered: Double?
        public var gestureWidth: Double?
        public var gestureHeight: Double?
        /// The beat pattern, in shoulder widths. Nil if not measured, or made before 0.13.
        public var beatSpread: Double?
        public var rebound: Double?
        public var handSpeed: Double?
        public var beatsPerBar: Int?
        public var barDifference: Double?

        init(track: MotionTrack, dominant: Side, runs: [PulseRun]?, kind: SoundKind = .metronome) {
            let analysis = BeatDetector().analyse(track, hand: dominant)
            let hands = HandComparator().analyse(track, dominant: dominant)
            beats = analysis.beats.map(\.time)
            tempo = analysis.tempo
            variation = analysis.variation
            mirroring = hands.fraction(.mirroring)
            independent = hands.fraction(.independent)
            resting = hands.fraction(.resting)
            leftCoverage = track.left.coverage
            rightCoverage = track.right.coverage
            let posture = PostureAnalyser().analyse(track)
            headLowered = posture.points.isEmpty ? nil : posture.fraction(.headLowered)
            let size = GestureSizer().analyse(track, dominant: dominant, tempo: tempo)
            gestureWidth = size.usual?.width
            gestureHeight = size.usual?.height
            let pattern = PatternAnalyser().analyse(track, hand: dominant, beats: analysis)
            beatSpread = pattern.spread
            rebound = pattern.rebound
            handSpeed = pattern.averageSpeed
            beatsPerBar = pattern.beatsPerBar
            barDifference = pattern.barDifference
            guard let runs else { return }
            let sound = SoundComparison(runs: runs, gesture: beats, path: track.gesturePath(dominant), kind: kind)
            metronomeTempo = sound.steadyTempo
            usualGap = sound.usualGap
            gapIsUnclear = sound.isUnclear
            usesBarPattern = sound.usesBarPattern
            moments = sound.moments.map { Moment(start: $0.start, end: $0.end, change: $0.change) }
        }
    }

    public private(set) var format = Self.currentFormat
    public var exported: Date
    public var app: App
    public var video: Video
    public var dominant: Side
    public var note: String
    /// Upright size the tracking was measured in, and the raw detections.
    public var trackWidth: Double
    public var trackHeight: Double
    public var frames: [FrameSample]
    /// What the app showed when the file was made.
    public var results: Results
    /// What was saved the last time the sound was compared.
    public var soundRecord: SoundRecord?
    /// Times and strengths of sudden sounds, including ones too weak to be used. Nil if there was no sound to read.
    public var onsets: [ClickDetector.Onset]?
    /// How strongly new sounds started, for finding the beat of music. Only when the sound was compared as music.
    public var strength: MusicBeatDetector.Strength?
    public var soundProblem: String?
    public var assessment: Assessment?

    public init(app: App, video: Video, dominant: Side, track: MotionTrack, soundRecord: SoundRecord?, onsets: [ClickDetector.Onset]?,
                strength: MusicBeatDetector.Strength? = nil, soundProblem: String? = nil, note: String = "", assessment: Assessment? = nil, date: Date = Date()) {
        exported = date
        self.app = app
        self.video = video
        self.dominant = dominant
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        trackWidth = track.width
        trackHeight = track.height
        frames = track.frames
        results = Results(track: track, dominant: dominant, runs: soundRecord?.runs, kind: soundRecord?.kind ?? .metronome)
        self.soundRecord = soundRecord
        self.onsets = onsets
        self.strength = strength.map { full in
            // Two decimals keep the file small.
            var short = full
            short.bands = full.bands.map { $0.map { ($0 * 100).rounded() / 100 } }
            return short
        }
        self.soundProblem = soundProblem
        self.assessment = assessment
    }

    /// The same detections put through the current version of the calculations. The sound is always compared if it was heard.
    public func recalculated() -> Results {
        let track = MotionTrack(width: trackWidth, height: trackHeight, frames: frames)
        if let strength, let kind = soundRecord?.kind, kind != .metronome {
            return Results(track: track, dominant: dominant, runs: MusicBeatDetector().runs(in: strength), kind: kind)
        }
        return Results(track: track, dominant: dominant,
                runs: onsets.map { ClickDetector().runs(from: $0).skippingCountIn(soundRecord?.countIn ?? 0) })
    }

    // MARK: The file

    public static let suffix = ".maestra.json"

    /// The session's name and the time of export, such as "Spring concert 2026-12-30 14-05-32.maestra.json".
    public static func fileName(for sessionName: String, date: Date, timeZone: TimeZone = .current) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let cleaned = sessionName.components(separatedBy: unsafe).joined(separator: "-")
        var name = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ".- ").union(.whitespaces))
        // File names are limited to 255 bytes, and accents or emoji take several each.
        while name.count > 80 || name.utf8.count > 180 { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = timeZone
        format.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "\(name.isEmpty ? "Session" : name) \(format.string(from: date))\(suffix)"
    }

    /// Writes the file into the folder and returns where it is.
    public func write(to folder: URL, sessionName: String) throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let url = folder.appendingPathComponent(Self.fileName(for: sessionName, date: exported))
        try encoder.encode(self).write(to: url, options: .atomic)
        return url
    }

    public static func read(_ url: URL) throws -> Diagnostic {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Diagnostic.self, from: Data(contentsOf: url))
    }
}
