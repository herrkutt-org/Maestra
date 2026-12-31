import Foundation
import MaestraMotion
import MaestraSound
import MaestraStore

// Reads a diagnostic file from the app and compares what the phone showed with what the current code gives.
guard CommandLine.arguments.count == 2 else {
    print("Usage: maestra-diagnose <file\(Diagnostic.suffix)>")
    exit(1)
}

func number(_ value: Double?, _ digits: Int = 1) -> String { value.map { String(format: "%.\(digits)f", $0) } ?? "none" }

do {
    let file = try Diagnostic.read(URL(fileURLWithPath: CommandLine.arguments[1]))
    let old = file.results, new = file.recalculated()
    print("Maestra \(file.app.version) (\(file.app.build)) on \(file.app.device), \(file.app.system)")
    print("Video: \(number(file.video.duration)) s, \(Int(file.video.width))x\(Int(file.video.height)), \(number(file.video.frameRate)) fps, sound: \(file.video.hasSound ? "yes" : "no")")
    print("Dominant hand: \(file.dominant.rawValue). Frames: \(file.frames.count)")
    if !file.note.isEmpty { print("Note: \(file.note)") }
    if let problem = file.soundProblem { print("Sound problem: \(problem)") }

    print("\n" + "".padding(toLength: 26, withPad: " ", startingAt: 0) + "phone     now")
    func row(_ title: String, _ a: String, _ b: String) {
        print(title.padding(toLength: 26, withPad: " ", startingAt: 0) + a.padding(toLength: 10, withPad: " ", startingAt: 0) + b)
    }
    row("Left hand tracked, %", number(old.leftCoverage * 100), number(new.leftCoverage * 100))
    row("Right hand tracked, %", number(old.rightCoverage * 100), number(new.rightCoverage * 100))
    row("Beats", "\(old.beats.count)", "\(new.beats.count)")
    row("Gesture tempo", number(old.tempo), number(new.tempo))
    row("Variation, %", number(old.variation.map { $0 * 100 }), number(new.variation.map { $0 * 100 }))
    row("Mirroring, %", number(old.mirroring * 100), number(new.mirroring * 100))
    row("Independent, %", number(old.independent * 100), number(new.independent * 100))
    row("Resting, %", number(old.resting * 100), number(new.resting * 100))
    row("Head lowered, %", number(old.headLowered.map { $0 * 100 }), number(new.headLowered.map { $0 * 100 }))
    row("Gesture width", number(old.gestureWidth, 2), number(new.gestureWidth, 2))
    row("Gesture height", number(old.gestureHeight, 2), number(new.gestureHeight, 2))
    row("Beat height spread", number(old.beatSpread, 2), number(new.beatSpread, 2))
    row("Rebound", number(old.rebound, 2), number(new.rebound, 2))
    row("Average hand speed", number(old.handSpeed, 2), number(new.handSpeed, 2))
    row("Beats in the bar", old.beatsPerBar.map(String.init) ?? "-", new.beatsPerBar.map(String.init) ?? "-")
    row("Difference between bars", number(old.barDifference, 2), number(new.barDifference, 2))
    row("Metronome or music heard", number(old.metronomeTempo), number(new.metronomeTempo))
    func gap(_ results: Diagnostic.Results) -> String { results.gapIsUnclear == true ? "unclear" : number(results.usualGap.map { $0 * 1000 }, 0) }
    row("Usual gap, ms", gap(old), gap(new))
    row("Followed bar pattern", "\(old.usesBarPattern ?? false)", "\(new.usesBarPattern ?? false)")

    if let record = file.soundRecord {
        print("\nSound compared as \(record.kind.rawValue), setting \(number(record.setting))")
    } else {
        print("\nThe sound was not compared on the phone.")
    }
    if let onsets = file.onsets {
        print("Sudden sounds: \(onsets.count), of which \(onsets.filter { $0.salience >= ClickDetector.usableSalience }.count) strong enough to use")
    }
    for moment in new.moments ?? [] {
        print(String(format: "  %.1f to %.1f s: up to %+.0f ms from usual", moment.start, moment.end, moment.change * 1000))
    }
    if file.assessment != nil { print("Scores are included.") }
} catch {
    FileHandle.standardError.write(Data("Could not read this file: \(error)\n".utf8))
    exit(1)
}
