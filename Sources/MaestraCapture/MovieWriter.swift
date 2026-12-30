import AVFoundation

/// Writes camera and microphone samples to a movie. Use it from one queue only.
public final class MovieWriter: @unchecked Sendable {
    public enum Failure: LocalizedError {
        case empty, stopped(String)
        public var errorDescription: String? {
            switch self {
            case .empty: return "Nothing was recorded."
            case .stopped(let why): return "The recording stopped: \(why)"
            }
        }
    }

    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audio: AVAssetWriterInput?
    private var start: CMTime?
    private var last = CMTime.invalid
    /// Frames that could not be saved because the phone was too busy.
    public private(set) var dropped = 0

    public init(url: URL, video videoSettings: [String: Any], audio audioSettings: [String: Any]?) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Keeps what was recorded so far readable if the app is closed suddenly.
        writer.movieFragmentInterval = CMTime(value: 5, timescale: 1)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        audio = audioSettings.map { AVAssetWriterInput(mediaType: .audio, outputSettings: $0) }
        audio?.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { throw Failure.stopped("this video format can't be saved") }
        writer.add(video)
        if let audio, writer.canAdd(audio) { writer.add(audio) }
        guard writer.startWriting() else { throw Failure.stopped(reason) }
    }

    /// Returns true for the first frame, which is where the movie starts.
    @discardableResult public func add(video sample: CMSampleBuffer) throws -> Bool {
        try check()
        let time = CMSampleBufferGetPresentationTimeStamp(sample), isFirst = start == nil
        if isFirst {
            writer.startSession(atSourceTime: time)
            start = time
        }
        guard video.isReadyForMoreMediaData, video.append(sample) else {
            try check()
            dropped += 1
            return isFirst
        }
        last = time
        return isFirst
    }

    /// Sound from before the first frame is left out.
    public func add(audio sample: CMSampleBuffer) throws {
        guard let start, let audio, CMSampleBufferGetPresentationTimeStamp(sample) >= start else { return }
        try check()
        if audio.isReadyForMoreMediaData { audio.append(sample) }
    }

    public func finish() async throws {
        guard start != nil, last.isValid else {
            writer.cancelWriting()
            throw Failure.empty
        }
        try check()
        video.markAsFinished()
        audio?.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw Failure.stopped(reason) }
    }

    /// Includes the code, which is what identifies the cause when someone reports it.
    private var reason: String {
        guard let error = writer.error as NSError? else { return "unknown error" }
        let cause = (error.userInfo[NSUnderlyingErrorKey] as? NSError).map { ", \($0.code)" } ?? ""
        return "\(error.localizedDescription) (\(error.code)\(cause))"
    }

    private func check() throws {
        if writer.status == .failed { throw Failure.stopped(reason) }
    }
}
