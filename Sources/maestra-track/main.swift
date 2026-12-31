import Foundation
import MaestraMotion
import MaestraSound
import MaestraStore

let usage = """
Usage: maestra-track <video> [--out <folder>] [--dominant left|right] [--trail <seconds>]

Writes <name>-overlay.mp4 and <name>.motion.json to the output folder.
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

/// Prints every 10%. The tracker calls it one frame at a time, never concurrently.
final class ProgressReporter: @unchecked Sendable {
    private var shown = -10
    func report(_ fraction: Double) {
        let percent = Int(fraction * 100)
        if percent >= shown + 10 { shown = percent; print("Tracking \(percent)%") }
    }
}

var arguments = Array(CommandLine.arguments.dropFirst())
var style = OverlayStyle()
var input: URL?
var folder = URL(fileURLWithPath: "Output")

while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    func value() -> String {
        guard !arguments.isEmpty else { fail("\(argument) needs a value.\n\n\(usage)") }
        return arguments.removeFirst()
    }
    switch argument {
    case "--out": folder = URL(fileURLWithPath: value())
    case "--dominant":
        guard let side = Side(rawValue: value()) else { fail("--dominant must be left or right.") }
        style.dominant = side
    case "--trail":
        guard let seconds = Double(value()), seconds > 0 else { fail("--trail must be a positive number.") }
        style.trailDuration = seconds
    case "-h", "--help": print(usage); exit(0)
    default:
        guard !argument.hasPrefix("-"), input == nil else { fail("Unexpected argument: \(argument)\n\n\(usage)") }
        input = URL(fileURLWithPath: argument)
    }
}
guard let input else { fail(usage) }
guard FileManager.default.fileExists(atPath: input.path) else { fail("File not found: \(input.path)") }

do {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let name = input.deletingPathExtension().lastPathComponent
    let videoOut = folder.appendingPathComponent("\(name)-overlay.mp4")
    let dataOut = folder.appendingPathComponent("\(name).motion.json")

    let started = Date()
    let reporter = ProgressReporter()
    let track = try await VideoTracker().track(input) { reporter.report($0) }
    let seconds = Date().timeIntervalSince(started)
    guard !track.frames.isEmpty else { fail("No frames could be read from this video.") }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(track).write(to: dataOut)

    let analysis = BeatDetector().analyse(track, hand: style.dominant)
    print("Drawing overlay")
    // Replaces only this tool's own previous output for the same video.
    try? FileManager.default.removeItem(at: videoOut)
    try await OverlayRenderer(track: track, style: style, beats: analysis.beats).export(video: input, to: videoOut)

    print(String(format: "\nFrames analysed: %d in %.1f s (%.0f per second)", track.frames.count, seconds, Double(track.frames.count) / seconds))
    for side in [style.dominant, style.dominant.opposite] {
        let hand = track.trajectory(side)
        print(String(format: "%@ hand: tracked in %.0f%% of frames, %d unbroken stretch(es)",
                     side.rawValue.capitalized, hand.coverage * 100, hand.segments.count))
    }
    print("Beats found: \(analysis.beats.count) (estimated)")
    if let tempo = analysis.tempo, let variation = analysis.variation {
        print(String(format: "Tempo: about %.0f beats per minute, typical variation %.0f%%", tempo, variation * 100))
    } else {
        print("Tempo: too few or too irregular beats to estimate")
    }
    let hands = HandComparator().analyse(track, dominant: style.dominant)
    print("Non-dominant hand: " + HandRelationship.Kind.allCases
        .map { String(format: "%@ %.0f%%", $0.rawValue, hands.fraction($0) * 100) }.joined(separator: ", "))
    let posture = PostureAnalyser().analyse(track)
    print(String(format: "Posture measured for %.0f s, head lowered %.0f%% of it", posture.measuredDuration, posture.fraction(.headLowered) * 100))
    for m in posture.moments { print(String(format: "  %.1f to %.1f s: %@", m.start, m.end, m.kind.rawValue)) }
    let size = GestureSizer().analyse(track, dominant: style.dominant, tempo: analysis.tempo)
    if let usual = size.usual, let range = size.range {
        print(String(format: "Gesture usually %.2f wide and %.2f high in shoulder widths, size from %.2f to %.2f", usual.width, usual.height, range.lowerBound, range.upperBound))
    }
    for m in size.moments { print(String(format: "  %.1f to %.1f s: %.0f%% of usual size", m.start, m.end, m.ratio * 100)) }
    // Looks for a metronome only. Ordinary music is reported as no clear metronome.
    do {
        let runs = try await ClickDetector().detect(input)
        let sound = SoundComparison(runs: runs, gesture: analysis.beats.map(\.time), path: track.gesturePath(style.dominant))
        if runs.isEmpty { print("Sound: no clear metronome heard") }
        for run in runs { print(String(format: "Metronome: %d clicks heard from %.1f to %.1f s", run.clicks.count, run.start, run.end)) }
        if let tempo = sound.steadyTempo { print(String(format: "Metronome tempo: %.1f", tempo)) }
        if let usual = sound.usualGap { print(String(format: "Gesture against sound: usually %+.0f ms (minus is early), relation %@", usual * 1000, String(describing: sound.relation))) }
        for moment in sound.moments { print(String(format: "  %.1f to %.1f s: up to %+.0f ms from usual", moment.start, moment.end, moment.change * 1000)) }
        for change in sound.changes {
            print(String(format: "  Tempo change at %.1f s: %.0f to %.0f, together again after %@", change.time, change.from, change.to, change.beatsToSettle.map { "\($0) beats" } ?? "an unknown time"))
        }
    } catch SoundError.noSound {
        print("Sound: none in this video")
    }
    print("Video: \(videoOut.path)\nData:  \(dataOut.path)")
} catch {
    fail("Error: \(error.localizedDescription)")
}
