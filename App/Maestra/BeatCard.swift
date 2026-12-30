import MaestraMotion
import SwiftUI

struct BeatCard: View {
    let analysis: BeatAnalysis

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Beat and tempo").font(.system(.title3, design: .serif))
            if let tempo = analysis.tempo, let variation = analysis.variation {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(tempo, format: .number.precision(.fractionLength(0)))
                        .font(.system(size: 44, weight: .semibold, design: .serif)).foregroundStyle(Theme.gold)
                    Text("beats per minute, estimated").foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
                row("Beats found", Text(analysis.beats.count, format: .number))
                row("Typical variation between beats", Text(variation, format: .percent.precision(.fractionLength(0))))
            } else {
                Text("No steady tempo found").font(.headline)
                Text("There were too few beats, or their spacing varied too much, to estimate one. Expressive timing can cause this.")
                    .foregroundStyle(Theme.secondary)
                row("Beats found", Text(analysis.beats.count, format: .number))
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(Theme.beat).frame(width: 12, height: 12).accessibilityHidden(true)
                Text("Yellow dots mark the lowest points of your dominant hand. This is experimental and has been checked against a metronome only once: 79 for a setting of 80. It can count a rebound as a beat or miss a smooth or sideways one. Some variation comes from the shape of the beat pattern, not from unsteady timing.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private func row(_ title: String, _ value: Text) -> some View {
        HStack { Text(title); Spacer(); value.monospacedDigit() }.accessibilityElement(children: .combine)
    }
}
