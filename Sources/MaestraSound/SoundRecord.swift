import Foundation

/// What the conductor said the sound is.
public enum SoundKind: String, Codable, CaseIterable, Sendable {
    case metronome, recordedMusic, liveEnsemble
}

/// What was heard in a session's video. Only the times of clicks or beats are kept, never the sound itself.
public struct SoundRecord: Codable, Equatable, Sendable {
    /// Increase when detection changes, so older results are listened to again.
    public static let currentVersion = 1

    public private(set) var version = Self.currentVersion
    public var kind: SoundKind
    /// The metronome setting, if the conductor gave one. Used only to check what was heard.
    public var setting: Double?
    public var runs: [PulseRun]
    /// Beats of count-in, already left out of `runs` for a metronome. Missing in older records.
    public private(set) var countIn: Int?

    public init(kind: SoundKind, setting: Double?, runs: [PulseRun], countIn: Int = 0) {
        self.kind = kind
        self.setting = setting
        self.runs = kind == .metronome ? runs.skippingCountIn(countIn) : runs
        self.countIn = countIn > 0 ? countIn : nil
    }

    public var isCurrent: Bool { version == Self.currentVersion }
}
