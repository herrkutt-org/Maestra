import MaestraMotion
import SwiftUI

/// The video with its traces drawn live, and controls for studying it closely.
struct ReviewPlayerView: View {
    @ObservedObject var review: ReviewPlayer
    let track: MotionTrack
    let beats: [Beat]

    var body: some View {
        VStack(spacing: 14) {
            picture
            scrubber
            controls
            Picker("Speed", selection: $review.speed) {
                Text("¼ speed").tag(0.25)
                Text("½ speed").tag(0.5)
                Text("Full speed").tag(1.0)
            }
            .pickerStyle(.segmented)
            layers
        }
    }

    private var picture: some View {
        ZStack {
            PlayerSurface(player: review.player)
            TimelineView(.animation(paused: !review.isPlaying)) { _ in
                overlay(at: review.liveTime)
            }
            .allowsHitTesting(false)
        }
        .aspectRatio(track.width / track.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { review.toggle() }
        .accessibilityElement()
        .accessibilityLabel("Conducting video with hand traces")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Plays or pauses")
        .accessibilityAction { review.toggle() }
        // Limits an upright video to 520 points tall, so the controls stay on screen with it.
        .frame(maxWidth: 520 * track.width / track.height)
        .frame(maxWidth: .infinity)
    }

    private func overlay(at time: Double) -> some View {
        let renderer = OverlayRenderer(track: track, style: review.style, beats: beats)
        return Canvas { context, size in
            context.withCGContext { cg in
                // The renderer draws from the bottom-left, as video export does.
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: 1, y: -1)
                renderer.draw(at: time, size: size, in: cg)
            }
        }
    }

    private var scrubber: some View {
        VStack(spacing: 2) {
            Slider(value: Binding(get: { review.time }, set: { review.pause(); review.seek(to: $0) }),
                   in: 0...max(review.timeline.duration, 0.1))
                .accessibilityLabel("Position")
                .accessibilityValue(clock(review.time))
            HStack {
                Text(String(format: "%d:%05.2f", Int(review.time) / 60, review.time.truncatingRemainder(dividingBy: 60)))
                Spacer()
                Text(clock(review.timeline.duration))
            }
            .font(.caption).monospacedDigit().foregroundStyle(Theme.secondary)
        }
    }

    private var controls: some View {
        HStack {
            button("backward.end.fill", "Previous beat", caption: "Beat") { review.stepBeat(false) }
                .disabled(beats.isEmpty)
            button("chevron.left", "Previous frame", caption: "Frame") { review.stepFrame(false) }
            Button { review.toggle() } label: {
                Image(systemName: review.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 52)).frame(maxWidth: .infinity)
            }
            .accessibilityLabel(review.isPlaying ? "Pause" : "Play")
            button("chevron.right", "Next frame", caption: "Frame") { review.stepFrame(true) }
            button("forward.end.fill", "Next beat", caption: "Beat") { review.stepBeat(true) }
                .disabled(beats.isEmpty)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.gold)
    }

    private func button(_ icon: String, _ name: String, caption: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3)
                Text(caption).font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
    }

    private var layers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Show on video").font(.subheadline).foregroundStyle(Theme.secondary)
            layer("Dominant hand (\(review.style.dominant.rawValue))", Theme.dominant, $review.style.showsDominant)
            layer("Non-dominant hand (\(review.style.dominant.opposite.rawValue))", Theme.nonDominant, $review.style.showsNonDominant)
            layer("Beats", Theme.beat, $review.style.showsBeats)
            HStack {
                Text("Trail length")
                Spacer()
                Picker("Trail length", selection: $review.style.trailDuration) {
                    Text("Short").tag(0.75)
                    Text("Medium").tag(1.5)
                    Text("Long").tag(3.0)
                }
                .labelsHidden()
            }
        }
        .card()
    }

    private func layer(_ title: String, _ colour: Color, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                Circle().fill(colour).frame(width: 12, height: 12).accessibilityHidden(true)
                Text(title)
            }
        }
    }
}
