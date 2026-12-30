import AVFoundation
import Foundation
import SyntheticConductor
import Testing
@testable import MaestraCapture

@Suite struct SetupMonitorTests {
    /// A person about four metres away, in the middle of a sideways picture.
    private func sample(_ time: Double = 0, torso: Double = 0.16, x: Double = 0.5, y: Double = 0.4) -> SetupSample {
        var s = SetupSample(time: time, size: CGSize(width: 1920, height: 1080), brightness: 0.5)
        s.neck = CGPoint(x: x, y: y)
        s.head = CGPoint(x: x, y: y - torso * 0.5)
        s.hips = CGPoint(x: x, y: y + torso)
        s.shoulderWidth = torso * 0.75 * 1080
        s.leftWrist = true
        s.rightWrist = true
        return s
    }

    private func problems(_ samples: [SetupSample]) -> [SetupMonitor.Item] {
        var monitor = SetupMonitor()
        samples.forEach { monitor.add($0) }
        #expect(monitor.isReady == monitor.checks.allSatisfy(\.isGood) || monitor.checks.count < 6)
        return monitor.checks.filter { !$0.isGood }.map(\.item)
    }

    @Test func aGoodSetupIsReady() {
        var monitor = SetupMonitor()
        #expect(!monitor.isReady && monitor.checks.isEmpty)
        monitor.add(sample())
        #expect(monitor.isReady)
    }

    @Test func noticesEachProblem() {
        #expect(problems([sample(torso: 0.07)]) == [.distance])
        #expect(problems([sample(torso: 0.5, y: 0.5)]) == [.distance])
        #expect(problems([sample(x: 0.08)]) == [.distance])
        #expect(problems([sample(y: 0.12)]) == [.distance])
        var hidden = sample(); hidden.hips = nil
        #expect(problems([hidden]) == [.hips])
        var hand = sample(); hand.leftWrist = false
        #expect(problems([hand]) == [.hands])
        var dark = sample(); dark.brightness = 0.05
        #expect(problems([dark]) == [.light])
        var upright = sample(); upright.size = CGSize(width: 1080, height: 1920)
        #expect(problems([upright]).contains(.sideways))
        #expect(problems([SetupSample(time: 0, size: CGSize(width: 1920, height: 1080), brightness: 0.5)]) == [.person])
    }

    @Test func aHandHiddenForAMomentIsNotAProblem() {
        var hand = sample(1.2); hand.leftWrist = false
        #expect(problems([sample(0.2), sample(0.7), hand, sample(1.7)]).isEmpty)
        // Old frames are forgotten.
        #expect(problems([sample(0), hand].map { var s = $0; if !s.leftWrist { s.time = 9 }; return s }) == [.hands])
    }

    /// Real Apple Vision on the SIMULATED figure.
    @Test func readsAFrame() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("setup-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        try await SyntheticConductor(duration: 0.5).write(to: url)
        let video = try await Samples(url).video
        let found = try await onOwnThread { try video.compactMap { CMSampleBufferGetImageBuffer($0) }.map { try SetupSample($0, time: 0) } }
        // Vision on GitHub's virtual Macs misses some frames.
        let seen = try #require(found.first { $0.neck != nil && $0.leftWrist && $0.rightWrist })
        #expect(abs(try #require(seen.neck).x - 0.5) < 0.05 && seen.hips != nil)
        #expect(abs(try #require(seen.shoulderWidth) - SyntheticConductor.shoulderWidth) < 45)
        #expect(seen.brightness > 0.2 && seen.brightness < 0.95)
    }
}

/// Reading video and running Vision wait for the system. On Swift's shared threads that could block every other test.
private func onOwnThread<T>(_ work: @escaping () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { done in
        DispatchQueue(label: "test.reading").async { done.resume(with: Result { try work() }) }
    }
}

/// A movie's samples, standing in for the camera and microphone.
private struct Samples {
    var video: [CMSampleBuffer] = []

    init(_ url: URL) async throws {
        let asset = AVURLAsset(url: url), reader = try AVAssetReader(asset: asset)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange])
        reader.add(output)
        reader.startReading()
        video = try await onOwnThread {
            var found: [CMSampleBuffer] = []
            while let sample = output.copyNextSampleBuffer() { if CMSampleBufferGetImageBuffer(sample) != nil { found.append(sample) } }
            return found
        }
    }

    /// Quiet sound with one loud moment.
    static func audio(from start: Double, length: Double, loudAt: Double) throws -> [CMSampleBuffer] {
        let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, channels: 1, interleaved: true)!
        return try stride(from: start, to: start + length, by: 0.02).map { time in
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 960)!
            buffer.frameLength = 960
            for n in 0..<960 {
                let t = time + Double(n) / 48_000
                buffer.int16ChannelData![0][n] = t >= loudAt && t < loudAt + 0.05 ? (n % 20 < 10 ? 20_000 : -20_000) : 0
            }
            var sample: CMSampleBuffer?
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: CMTime(seconds: time, preferredTimescale: 48_000), decodeTimeStamp: .invalid)
            CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: format.formatDescription, sampleCount: 960, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample)
            CMSampleBufferSetDataBufferFromAudioBufferList(sample!, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: buffer.audioBufferList)
            return sample!
        }
    }
}

@Suite struct MovieWriterTests {
    private let folder = FileManager.default.temporaryDirectory
    private let video: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720]
    private let audio: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1]

    /// Early and late depend on the picture and sound staying in step.
    @Test func keepsPictureAndSoundInStep() async throws {
        let source = folder.appendingPathComponent("source-\(UUID().uuidString).mp4"), url = folder.appendingPathComponent("movie-\(UUID().uuidString).mov")
        defer { for file in [source, url] { try? FileManager.default.removeItem(at: file) } }
        try await SyntheticConductor(duration: 3).write(to: source)
        let frames = try await Samples(source).video
        let writer = try MovieWriter(url: url, video: video, audio: audio)
        // Sound is already running when the picture starts, and frame 15 is the first one kept.
        var sound = try Samples.audio(from: 0, length: 3, loudAt: 1.5)[...]
        var firsts = 0
        for frame in frames.dropFirst(15) {
            let time = CMSampleBufferGetPresentationTimeStamp(frame)
            while !(try add(frame, writer, &firsts)) { try await Task.sleep(nanoseconds: 5_000_000) }
            while let next = sound.first, CMSampleBufferGetPresentationTimeStamp(next) <= time {
                try writer.add(audio: next)
                sound.removeFirst()
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }
        try await writer.finish()
        #expect(firsts == 1)

        let asset = AVURLAsset(url: url)
        #expect(abs(try await asset.load(.duration).seconds - 2.5) < 0.1)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
        reader.add(output)
        reader.startReading()
        let loud: Double? = try await onOwnThread {
            while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
                let bytes = try block.dataBytes()
                let values = bytes.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
                if let i = values.firstIndex(where: { abs(Int($0)) > 8000 }) {
                    return CMSampleBufferGetPresentationTimeStamp(sample).seconds + Double(i) / 48_000
                }
            }
            return nil
        }
        // Loud at 1.5 s, and the movie starts at 0.5 s.
        #expect(abs(try #require(loud) - 1.0) < 0.01)
    }

    /// Tries again when the writer is busy, which a camera could not do.
    private func add(_ frame: CMSampleBuffer, _ writer: MovieWriter, _ firsts: inout Int) throws -> Bool {
        let before = writer.dropped
        if try writer.add(video: frame) { firsts += 1 }
        return writer.dropped == before
    }

    @Test func nothingRecordedIsAnError() async throws {
        let url = folder.appendingPathComponent("movie-\(UUID().uuidString).mov")
        let writer = try MovieWriter(url: url, video: video, audio: nil)
        await #expect(throws: MovieWriter.Failure.self) { try await writer.finish() }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
