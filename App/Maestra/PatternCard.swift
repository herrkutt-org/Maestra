import Charts
import MaestraMotion
import SwiftUI

/// Passages where neighbouring bars differed much more than usual.
struct PatternChanges: View {
    let pattern: BeatPattern
    let onSelect: (Double) -> Void

    var body: some View {
        ForEach(pattern.changes, id: \.start) { change in
            MomentRow(title: "Pattern changed", start: change.start, end: change.end, onSelect: onSelect)
        }
    }
}

/// The shape of the beat pattern: where beats landed, how far the hand rebounded, and how alike the bars were.
struct PatternCard: View {
    let pattern: BeatPattern
    let onSelect: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Beat pattern").font(.system(.title3, design: .serif))
            if pattern.isEmpty {
                Text("There were too few beats to describe a pattern.").foregroundStyle(Theme.secondary)
            } else {
                Text("Your dominant hand, measured in widths of your own shoulders").font(.subheadline).foregroundStyle(Theme.secondary)
                if let example = pattern.example { drawing(example) }
                repeats
                Text("Where your beats landed").font(.headline)
                if let below = pattern.belowShoulders {
                    row("Usual height", "\(number(abs(below))) \(below >= 0 ? "below" : "above") your shoulders")
                }
                if let spread = pattern.spread { row("Middle half of beats within", number(spread)) }
                chart
                Text("Rebound and speed").font(.headline)
                if let rebound = pattern.rebound, let range = pattern.reboundRange {
                    row("Usual rise after a beat", number(rebound))
                    row("Middle half of rises", "\(number(range.lowerBound)) to \(number(range.upperBound))")
                }
                if let average = pattern.averageSpeed, let fast = pattern.fastSpeed {
                    row("Average hand speed, each second", number(average))
                    row("Fastest moments, each second", number(fast))
                }
                Text("This describes what happened and is not a score. Beats of a bar normally land and rebound differently, so some spread is part of the pattern. Beats Maestra missed, often sideways ones, aren't included. A change of pattern can be deliberate. Only the wrist is measured, not the baton, and movement towards the camera can't be seen.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    @ViewBuilder private var repeats: some View {
        if let bar = pattern.beatsPerBar, let difference = pattern.barDifference {
            row("Movement repeats", bar == 1 ? "every beat" : "every \(bar) beats")
            row("Usual difference between bars", number(difference))
            if pattern.changes.isEmpty {
                Text("No passage stood out as different from the bars around it.").foregroundStyle(Theme.secondary)
            } else {
                PatternChanges(pattern: pattern, onSelect: onSelect)
            }
        } else {
            Text("No regularly repeating pattern was found. Changing metres and expressive passages can cause this.").foregroundStyle(Theme.secondary)
        }
    }

    private func drawing(_ example: BeatPattern.Example) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PatternDrawing(example: example).frame(height: 180).frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel("Drawing of one bar of your beat pattern")
            Text("A steady bar, as the ensemble sees it. Yellow dots are the beats Maestra found.")
                .font(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            Button { onSelect(example.start) } label: {
                Label("Play this bar, at \(clock(example.start))", systemImage: "play.circle").frame(minHeight: 44)
            }
            .accessibilityHint("Plays the video from here")
        }
    }

    private var chart: some View {
        let reach = max(0.3, (pattern.levels.map { abs($0.offset) }.max() ?? 0) * 1.1)
        return VStack(alignment: .leading, spacing: 8) {
            Chart(pattern.levels, id: \.time) { level in
                RuleMark(y: .value("Usual", 0)).foregroundStyle(Theme.secondary.opacity(0.3))
                PointMark(x: .value("Time", level.time), y: .value("Height", level.offset))
                    .foregroundStyle(Theme.beat).symbolSize(50)
            }
            .chartYScale(domain: -reach...reach)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel { Text(clock(value.as(Double.self) ?? 0)).foregroundStyle(Theme.secondary) }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.secondary.opacity(0.2))
                    AxisValueLabel().foregroundStyle(Theme.secondary)
                }
            }
            .chartOverlay { proxy in
                GeometryReader { space in
                    Color.clear.contentShape(Rectangle()).onTapGesture { place in
                        guard let frame = proxy.plotFrame else { return }
                        if let time: Double = proxy.value(atX: place.x - space[frame].minX) { onSelect(max(0, time)) }
                    }
                }
            }
            .frame(height: 130)
            Text("Each beat, higher or lower than your usual height. Tap to play from there.").font(.caption).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chart of the height of each beat over time.")
    }

    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(2))) }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).monospacedDigit() }.accessibilityElement(children: .combine)
    }
}

/// One real bar, not an average, drawn to scale.
private struct PatternDrawing: View {
    let example: BeatPattern.Example

    var body: some View {
        Canvas { context, size in
            let xs = example.path.map(\.x), ys = example.path.map(\.y)
            guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return }
            let scale = min((size.width - 24) / max(right - left, 0.1), (size.height - 24) / max(bottom - top, 0.1))
            func place(_ point: TrajectoryPoint) -> CGPoint {
                CGPoint(x: size.width / 2 + (point.x - (left + right) / 2) * scale, y: size.height / 2 + (point.y - (top + bottom) / 2) * scale)
            }
            var line = Path()
            line.addLines(example.path.map(place))
            context.stroke(line, with: .color(Theme.dominant), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            for beat in example.beats {
                let centre = place(beat)
                context.fill(Path(ellipseIn: CGRect(x: centre.x - 6, y: centre.y - 6, width: 12, height: 12)), with: .color(Theme.beat))
            }
        }
    }
}
