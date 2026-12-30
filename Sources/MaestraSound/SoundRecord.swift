import Foundation

/// What the conductor said the sound is.
public enum SoundKind: String, Codable, CaseIterable, Sendable {
    case metronome, recordedMusic, liveEnsemble
}

/// What was heard in a session's video. Only the times of clicks are kept, never the sound itself.
public struct SoundRecord: Codable, Equatable, Sendable {
    /// Increase when detection changes, so older results are listened to again.
    public static let currentVersion = 1

    public private(set) var version = Self.currentVersion
    public var kind: SoundKind
    /// The metronome setting, if the conductor gave one. Used only to check what was heard.
    public var setting: Double?
    public var runs: [PulseRun]

    public init(kind: SoundKind, setting: Double?, runs: [PulseRun]) {
        self.kind = kind
        self.setting = setting
        self.runs = runs
    }

    public var isCurrent: Bool { version == Self.currentVersion }
}
