import AVKit
import MaestraMotion
import PhotosUI
import SwiftUI

struct TraceView: View {
    @StateObject private var model = TraceModel()
    @AppStorage("dominantHand") private var dominant = Side.right
    @State private var selection: PhotosPickerItem?

    var body: some View {
        ScrollViewReader { scroll in ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                switch model.phase {
                case .ready: setup
                case .working(let label, let progress): working(label, progress)
                case .finished(let result): 
                    ResultView(result: result, showVideo: { withAnimation { scroll.scrollTo(ResultView.videoID, anchor: .top) } },
                               onDone: { model.reset() })
                case .failed(let message): failure(message)
                }
            }
            .padding(20)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        } }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .tint(Theme.gold)
        .onChange(of: selection) { _, item in
            guard let item else { return }
            model.start(item, dominant: dominant)
            selection = nil
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Maestra").font(.system(.largeTitle, design: .serif).weight(.semibold))
            Text("See your conducting. Shape your sound.").font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .padding(.top, 12)
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Trace your hands").font(.system(.title2, design: .serif))
            Text("Choose a video of yourself conducting, filmed from the front with both hands in view.")
                .foregroundStyle(Theme.secondary)
            Picker("Dominant hand", selection: $dominant) {
                Text("Right-handed").tag(Side.right)
                Text("Left-handed").tag(Side.left)
            }
            .pickerStyle(.segmented)
            PhotosPicker(selection: $selection, matching: .videos) {
                Text("Choose a video").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Theme.background)
            Label("Your video stays on this iPhone.", systemImage: "lock").font(.footnote).foregroundStyle(Theme.secondary)
        }
        .card()
    }

    private func working(_ label: String, _ progress: Double?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(label).font(.system(.title3, design: .serif))
            if let progress {
                ProgressView(value: progress)
                Text(progress, format: .percent.precision(.fractionLength(0))).monospacedDigit().foregroundStyle(Theme.secondary)
            } else {
                ProgressView()
            }
            Text("Keep Maestra open until this finishes.").font(.footnote).foregroundStyle(Theme.secondary)
            Button("Cancel") { model.reset() }
        }
        .card()
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("That didn't work").font(.system(.title3, design: .serif))
            Text(message).foregroundStyle(Theme.secondary)
            Button("Try another video") { model.reset() }
        }
        .card()
    }
}

private struct ResultView: View {
    let result: TraceResult
    let showVideo: () -> Void
    let onDone: () -> Void
    static let videoID = "video"
    @State private var player = AVPlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VideoPlayer(player: player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .id(Self.videoID)
            BeatCard(analysis: result.beats)
            HandCard(hands: result.hands, duration: result.duration, onSelect: play)
            VStack(alignment: .leading, spacing: 14) {
                Text("Tracking quality").font(.system(.title3, design: .serif))
                row("Dominant hand", result.style.dominant, result.dominantCoverage, Theme.dominant)
                row("Non-dominant hand", result.style.dominant.opposite, result.nonDominantCoverage, Theme.nonDominant)
                Text("How much of the video each hand could be followed for. This is not a conducting score.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
            .card()
            HStack {
                ShareLink(item: result.video) { Label("Save or share", systemImage: "square.and.arrow.up") }
                Spacer()
                Button("New video", action: onDone)
            }
        }
        .onAppear { player.replaceCurrentItem(with: AVPlayerItem(url: result.video)) }
        .onDisappear { player.pause() }
    }

    private func play(from time: Double) {
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
        showVideo()
    }

    private func row(_ title: String, _ side: Side, _ coverage: Double, _ colour: Color) -> some View {
        HStack {
            Circle().fill(colour).frame(width: 12, height: 12).accessibilityHidden(true)
            Text("\(title) (\(side.rawValue))")
            Spacer()
            Text(coverage, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct BeatCard: View {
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
                Text("Yellow dots mark the lowest points of your dominant hand. This is experimental and hasn't been checked against a metronome. It can count a rebound as a beat or miss a very smooth one. Some variation comes from the shape of the beat pattern, not from unsteady timing.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .card()
    }

    private func row(_ title: String, _ value: Text) -> some View {
        HStack { Text(title); Spacer(); value.monospacedDigit() }.accessibilityElement(children: .combine)
    }
}
