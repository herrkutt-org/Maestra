import Charts
import MaestraMotion
import SwiftUI

/// The passages where the gesture was clearly larger or smaller than usual.
struct SizeMoments: View {
    let size: GestureSize
    let onSelect: (Double) -> Void

    var body: some View {
        ForEach(size.moments, id: \.start) { moment in
            MomentRow(title: "\(moment.isLarger ? "Larger" : "Smaller"): \(percent(moment.ratio)) of usual",
                      start: moment.start, end: moment.end, onSelect: onSelect)
        }
    }
}

/// How much space the gestures used, and where that changed.
struct SizeCard: View {
    let size: GestureSize
    let dominant: Side
    let onSelect: (Double) -> Void

    private struct Mark: Identifiable {
        let id: Int
        let part: String
        let isDominant: Bool
        let point: GestureSize.Point
    }

    private var marks: [Mark] {
        var all: [Mark] = []
        for (isDominant, parts) in [(false, size.nonDominant), (true, size.dominant)] {
            for (index, part) in parts.enumerated() {
                for point in part { all.append(Mark(id: all.count, part: "\(isDominant) \(index)", isDominant: isDominant, point: point)) }
            }
        }
        return all
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Gesture size").font(.system(.title3, design: .serif))
            if let usual = size.usual, let range = size.range {
                Text("Your dominant hand, measured in widths of your own shoulders").font(.subheadline).foregroundStyle(Theme.secondary)
                row("Usual width", number(usual.width))
                row("Usual height", number(usual.height))
                row("Smallest to largest, corner to corner", "\(number(range.lowerBound)) to \(number(range.upperBound))")
                chart
                if size.moments.isEmpty {
                    Text("Your gesture stayed close to its usual size throughout.").foregroundStyle(Theme.secondary)
                } else {
                    Text("Where it changed most").font(.headline)
                    SizeMoments(size: size, onSelect: onSelect)
                }
                Text("This describes what happened and is not a score. Whether a size suits the music is for you to judge. Each point covers about \(Int(size.window.rounded())) seconds, so short changes are smoothed out. Movement towards the camera can't be seen, and only the wrist is measured, not the baton.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            } else {
                Text("Your dominant hand needs to be followed for longer to measure this.").foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private var chart: some View {
        let marks = marks
        let top = (marks.map(\.point.size).max() ?? 2) * 1.08
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                key("Dominant (\(dominant.rawValue))", Theme.dominant)
                key("Non-dominant", Theme.nonDominant)
            }
            Chart(marks) { mark in
                LineMark(x: .value("Time", mark.point.time), y: .value("Size", mark.point.size), series: .value("Hand", mark.part))
                    .foregroundStyle(mark.isDominant ? Theme.dominant : Theme.nonDominant)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .chartYScale(domain: 0...top)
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
            .frame(height: 150)
            Text("Size, corner to corner. Tap to play from there.").font(.caption).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chart of gesture size over time. The main changes are listed below it.")
    }

    private func key(_ title: String, _ colour: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 14, height: 4)
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).monospacedDigit() }.accessibilityElement(children: .combine)
    }
}
