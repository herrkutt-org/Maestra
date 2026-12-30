import Accelerate
import AVFoundation
import Foundation

public enum SoundError: LocalizedError {
    case noSound
    case unreadable(String)

    public var errorDescription: String? {
        switch self {
        case .noSound: return "This video has no sound."
        case .unreadable(let reason): return "The sound could not be read: \(reason)."
        }
    }
}

/// A compact description of a recording: when new sounds start, and how loud each millisecond is.
/// The recording itself is read in pieces and never kept in memory, copied or sent anywhere.
struct SoundEnvelope {
    static let sampleRate = 22_050.0
    static let window = 512
    static let hop = 110 // about 5 ms

    /// How much new energy arrived at each step.
    private(set) var onsets: [Float] = []
    /// The same for low, middle and high pitches separately, measured more slowly so that the soft attacks of wind
    /// instruments show. Used for music.
    private(set) var bands: [[Float]] = [[], [], []]
    /// Peak level in each millisecond, with low rumble removed. Used for exact timing.
    private(set) var level: [Float] = []
    private(set) var start = 0.0
    private(set) var duration = 0.0

    func time(ofOnset index: Double) -> Double { start + (index * Double(Self.hop) + Double(Self.window) / 2) / Self.sampleRate }

    static func read(_ url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> SoundEnvelope {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw SoundError.noSound }
        let length = try await asset.load(.duration).seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw SoundError.unreadable("the format is not supported") }
        reader.add(output)
        // Reading waits for data. On Swift's shared threads several readers at once could block every thread the
        // system needs to deliver that data, so it gets its own.
        let job = Job(reader: reader, output: output)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue(label: "maestra.sound", qos: .userInitiated).async {
                    continuation.resume(with: Result { try job.run(length: length, progress: progress) })
                }
            }
        } onCancel: {
            reader.cancelReading()
        }
    }

    /// Used by one queue at a time, so it is safe to hand over.
    private struct Job: @unchecked Sendable {
        let reader: AVAssetReader
        let output: AVAssetReaderTrackOutput

        func run(length: Double, progress: (@Sendable (Double) -> Void)?) throws -> SoundEnvelope {
            guard reader.startReading() else { throw failure }
            var builder = Builder(), isFirst = true
            while let buffer = output.copyNextSampleBuffer() {
                let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                if isFirst, time.isFinite { builder.envelope.start = time; isFirst = false }
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
                var samples = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size)
                samples.withUnsafeMutableBytes { bytes in
                    if let base = bytes.baseAddress { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes.count, destination: base) }
                }
                builder.add(samples)
                if length > 0, time.isFinite { progress?(min(1, time / length)) }
            }
            if reader.status == .cancelled { throw CancellationError() }
            guard reader.status == .completed else { throw failure }
            guard builder.count > 0 else { throw SoundError.noSound }
            return builder.finish()
        }

        private var failure: Error {
            reader.status == .cancelled ? CancellationError() : SoundError.unreadable(reader.error?.localizedDescription ?? "it stopped early")
        }
    }

    /// Builds the envelope piece by piece.
    struct Builder {
        var envelope = SoundEnvelope()
        private(set) var count = 0
        private var pending: [Float] = []
        private var levelPeak: Float = 0
        private var previousSample: Float = 0
        private var previousSpectrum = [Float](repeating: 0, count: SoundEnvelope.window / 2)
        /// The last few spectra, for the slower measure.
        private var recent = [[Float]](repeating: [Float](repeating: 0, count: SoundEnvelope.window / 2), count: 4)
        private var step = 0
        private let hann = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: SoundEnvelope.window, isHalfWindow: false)
        private let fft = vDSP.FFT(log2n: 9, radix: .radix2, ofType: DSPSplitComplex.self)!
        private let firstBin = Int(300 / (SoundEnvelope.sampleRate / Double(SoundEnvelope.window)))

        mutating func add(_ samples: [Float]) {
            for sample in samples {
                // The difference between neighbouring samples removes rumble and keeps sharp attacks.
                levelPeak = max(levelPeak, abs(sample - previousSample))
                previousSample = sample
                count += 1
                if Int(Double(count) * 1000 / SoundEnvelope.sampleRate) > envelope.level.count {
                    envelope.level.append(levelPeak)
                    levelPeak = 0
                }
            }
            pending += samples
            var position = 0
            while position + SoundEnvelope.window <= pending.count {
                envelope.onsets.append(newEnergy(pending[position..<(position + SoundEnvelope.window)]))
                position += SoundEnvelope.hop
            }
            pending.removeFirst(position)
        }

        func finish() -> SoundEnvelope {
            var done = envelope
            done.duration = Double(count) / SoundEnvelope.sampleRate
            return done
        }

        /// Total rise in level across all pitches since the previous step.
        private mutating func newEnergy(_ frame: ArraySlice<Float>) -> Float {
            let half = SoundEnvelope.window / 2
            let windowed = vDSP.multiply(frame, hann)
            var real = [Float](repeating: 0, count: half), imaginary = real, spectrum = real
            real.withUnsafeMutableBufferPointer { r in
                imaginary.withUnsafeMutableBufferPointer { i in
                    var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                    windowed.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half)) }
                    fft.forward(input: split, output: &split)
                    vDSP.absolute(split, result: &spectrum)
                }
            }
            // Compressed, so a quiet click still counts beside a loud sound.
            var scale = 100 / Float(half)
            vDSP_vsmul(spectrum, 1, &scale, &spectrum, 1, vDSP_Length(half))
            let levels = vForce.log1p(spectrum)
            var rise: Float = 0
            for bin in firstBin..<half { rise += max(0, levels[bin] - previousSpectrum[bin]) }
            previousSpectrum = levels

            // Compared with the loudest neighbouring pitch, so vibrato does not count as a new note.
            let earlier = recent[step % recent.count]
            earlier.withUnsafeBufferPointer { old in
                levels.withUnsafeBufferPointer { new in
                    for (band, bins) in [1..<9, 9..<47, 47..<(half - 1)].enumerated() {
                        var sum: Float = 0
                        for bin in bins { sum += max(0, new[bin] - max(old[bin - 1], old[bin], old[bin + 1])) }
                        envelope.bands[band].append(sum)
                    }
                }
            }
            recent[step % recent.count] = levels
            step += 1
            return rise
        }
    }
}
