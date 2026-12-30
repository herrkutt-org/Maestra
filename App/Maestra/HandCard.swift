import MaestraMotion
import SwiftUI

extension HandRelationship.Kind {
    var title: String {
        switch self {
        case .mirroring: return "Mirroring"
        case .independent: return "Independent"
        case .resting: return "Resting"
        }
    }

    var colour: Color {
        switch self {
        case .mirroring: return Theme.mirroring
        case .independent: return Theme.nonDominant
        case .resting: return Theme.resting
        }
    }
}

/// How the non-dominant hand relates to the dominant one. Tapping a moment plays the video from there.
struct HandCard: View {
    let hands: HandRelationship
    let duration: Double
    let onSelect: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hand independence").font(.system(.title3, design: .serif))
            if hands.spans.isEmpty || duration <= 0 {
                Text("Both hands need to be tracked together for longer to compare them.").foregroundStyle(Theme.secondary)
            } else {
                Text("What your non-dominant hand was doing").font(.subheadline).foregroundStyle(Theme.secondary)
                timeline
                ForEach(HandRelationship.Kind.allCases, id: \.self) { kind in
                    HStack {
                        swatch(kind)
                        Text(kind.title)
                        Spacer()
                        Text(hands.fraction(kind), format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                DisclosureGroup("All moments") {
                    ForEach(hands.spans, id: \.start) { span in
                        Button { onSelect(span.start) } label: {
                            HStack {
                                swatch(span.kind)
                                Text(span.kind.title)
                                Spacer()
                                Text("\(clock(span.start)) to \(clock(span.end))").monospacedDigit().foregroundStyle(Theme.secondary)
                                Image(systemName: "play.circle").foregroundStyle(Theme.gold)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Plays the video from here")
                    }
                }
                Text("This describes what happened and is not a score. Mirroring is often a deliberate choice. Experimental: the line between mirroring and independent is approximate.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private var timeline: some View {
        VStack(spacing: 6) {
            GeometryReader { space in
                let scale = space.size.width / duration
                ZStack(alignment: .leading) {
                    Theme.background
                    ForEach(hands.spans, id: \.start) { span in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(span.kind.colour)
                            .frame(width: max(2, span.duration * scale - 2))
                            .offset(x: span.start * scale)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(height: 28)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { place in onSelect(min(max(place.x / scale, 0), duration)) }
            }
            .frame(height: 44)
            HStack {
                Text(clock(0))
                Spacer()
                Text("Tap to play from there")
                Spacer()
                Text(clock(duration))
            }
            .font(.caption).monospacedDigit().foregroundStyle(Theme.secondary)
        }
        .accessibilityHidden(true) // The same information is listed under "All moments".
    }

    private func swatch(_ kind: HandRelationship.Kind) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(kind.colour).frame(width: 12, height: 12).accessibilityHidden(true)
    }

    private func clock(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
    }
}
