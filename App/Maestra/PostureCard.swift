import MaestraMotion
import MaestraStore
import SwiftUI

extension PostureReport.Kind {
    var title: String {
        switch self {
        case .headLowered: return "Head lowered"
        case .leftShoulderHigher: return "Left shoulder higher"
        case .rightShoulderHigher: return "Right shoulder higher"
        case .leanLeft: return "Leaning to your left"
        case .leanRight: return "Leaning to your right"
        }
    }
}

/// One tappable line that plays the video from a moment.
struct MomentRow: View {
    let title: String
    let start: Double
    let end: Double
    let onSelect: (Double) -> Void

    var body: some View {
        Button { onSelect(start) } label: {
            HStack {
                Text(title)
                Spacer()
                Text("\(clock(start)) to \(clock(end))").monospacedDigit().foregroundStyle(Theme.secondary)
                Image(systemName: "play.circle").foregroundStyle(Theme.gold)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Plays the video from here")
    }
}

extension PostureReport.Head {
    var title: String {
        switch self {
        case .raised: return "up"
        case .partlyLowered: return "lowered for part of it"
        case .lowered: return "lowered"
        }
    }
}

/// Whether the head was up in the second before each moment. Moments where it couldn't be followed are left out.
struct HeadMoments: View {
    let title: String
    let posture: PostureReport
    let times: [Double]
    let onSelect: (Double) -> Void

    var body: some View {
        ForEach(times, id: \.self) { time in
            if let head = posture.head(leadingTo: time) {
                MomentRow(title: "\(title): \(head.title)", start: max(0, time - 1), end: time, onSelect: onSelect)
            }
        }
    }
}

/// Where the head, shoulders or upper body moved away from their usual position.
struct PostureCard: View {
    let posture: PostureReport
    /// First beats after the hand was still.
    let starts: [Double]
    let onSelect: (Double) -> Void

    private var canSeeHead: Bool { posture.points.contains { $0.headDrop != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Posture").font(.system(.title3, design: .serif))
            if posture.points.isEmpty {
                Text("Your shoulders and hips need to be in view for longer to describe your posture.").foregroundStyle(Theme.secondary)
            } else {
                if canSeeHead { row("Head lowered", posture.fraction(.headLowered)) }
                row("One shoulder higher than usual", posture.fraction(.leftShoulderHigher, .rightShoulderHigher))
                row("Leaning more than usual", posture.fraction(.leanLeft, .leanRight))
                HeadMoments(title: "Head going into a start", posture: posture, times: starts, onSelect: onSelect)
                if posture.moments.isEmpty {
                    Text("Your posture stayed close to its usual position throughout.").foregroundStyle(Theme.secondary)
                } else {
                    DisclosureGroup("All moments") {
                        ForEach(Array(posture.moments.enumerated()), id: \.offset) { _, moment in
                            MomentRow(title: moment.kind.title, start: moment.start, end: moment.end, onSelect: onSelect)
                        }
                    }
                }
                if !canSeeHead {
                    Text("Your face couldn't be followed well enough to tell when your head was lowered.").foregroundStyle(Theme.secondary)
                }
                Text("This describes what happened and is not a score. Experimental. Everything is compared with your own usual position in this video, so a habit that lasts the whole time won't show. A lowered head often means reading the score, but Maestra can't see where your eyes are looking. A shoulder also rises naturally when its arm goes up.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private func row(_ title: String, _ share: Double) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(share, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sessions saved before posture was tracked need their video followed once more.
struct PostureUpdateCard: View {
    let session: Session
    let onUpdated: (MotionTrack) -> Void
    @EnvironmentObject private var store: SessionStore

    private enum Phase { case idle, working(Double), failed(String) }
    @State private var phase = Phase.idle
    @State private var task: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Posture").font(.system(.title3, design: .serif))
            switch phase {
            case .idle:
                Text("This session was analysed before Maestra could follow posture. It can go through the saved video again. Your scores and name for it stay as they are.")
                    .foregroundStyle(Theme.secondary)
                Button("Measure posture") { start() }.frame(minHeight: 44)
            case .working(let progress):
                Text("Going through the video. Keep Maestra open.").foregroundStyle(Theme.secondary)
                ProgressView(value: progress)
                Button("Cancel") { cancel() }.frame(minHeight: 44)
            case .failed(let message):
                Text(message).foregroundStyle(Theme.secondary)
                Button("Try again") { start() }.frame(minHeight: 44)
            }
        }
        .card()
        .onDisappear(perform: cancel)
    }

    private func cancel() {
        task?.cancel()
        phase = .idle
    }

    private func start() {
        phase = .working(0)
        let library = store.library, session = session
        task = Task {
            Device.keepAwake(true)
            defer { Device.keepAwake(false) }
            do {
                let track = try await VideoTracker().track(library.videoURL(for: session)) { @Sendable fraction in
                    Task { @MainActor in
                        if case .working(let shown) = phase, fraction - shown >= 0.01 { phase = .working(fraction) }
                    }
                }
                try Task.checkCancellation()
                guard track.frames.contains(where: { $0.body != nil }) else {
                    phase = .failed("Nobody could be followed in this video, so nothing was changed.")
                    return
                }
                try await Task.detached { try library.save(track, for: session) }.value
                onUpdated(track)
            } catch {
                if !Task.isCancelled { phase = .failed(error.localizedDescription) }
            }
        }
    }
}
