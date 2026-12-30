import Foundation
import MaestraMotion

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
    print("Video: \(videoOut.path)\nData:  \(dataOut.path)")
} catch {
    fail("Error: \(error.localizedDescription)")
}
