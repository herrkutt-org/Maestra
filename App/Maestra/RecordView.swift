import MaestraCapture
import MaestraMotion
import MaestraSound
import MaestraStore
import SwiftUI

/// Sets up the phone, then records. The checks advise, but never stop the conductor from recording.
struct RecordView: View {
    let onFinished: (Recording) -> Void
    @StateObject private var model: RecordModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @AppStorage("dominantHand") private var dominant = Side.right
    @AppStorage("frontCamera") private var front = true
    @AppStorage("clickUse") private var use = ClickUse.off
    @AppStorage("clickTempo") private var tempo = 80
    @AppStorage("clickBeats") private var beats = 4
    @AppStorage("recordDelay") private var delay = 10
    /// Seconds, or 0 to go on until stopped.
    @AppStorage("recordLimit") private var limit = 60

    init(box: RecordingBox, onFinished: @escaping (Recording) -> Void) {
        self.onFinished = onFinished
        _model = StateObject(wrappedValue: RecordModel(box: box))
    }

    private var track: ClickTrack { ClickTrack(tempo: tempo, beats: beats) }

    var body: some View {
        GeometryReader { space in
            let isWide = space.size.width > space.size.height
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                picture.frame(maxWidth: .infinity, maxHeight: isWide || model.isBusy ? .infinity : space.size.height * 0.4)
                if !model.isBusy {
                    controls.frame(maxWidth: isWide ? max(300, space.size.width * 0.42) : .infinity)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .task { await model.open(front: front) }
        .onDisappear { model.close() }
        .onChange(of: front) { _, front in Task { await model.use(front: front) } }
        .onChange(of: track) { _, _ in model.resetClickTest() }
        .onChange(of: scene) { _, scene in if scene == .background { model.stop() } }
        .interactiveDismissDisabled()
    }

    // MARK: The picture

    private var picture: some View {
        ZStack {
            Color.black
            PreviewSurface(preview: model.preview)
            overlay
        }
        .clipped()
    }

    @ViewBuilder private var overlay: some View {
        switch model.phase {
        case .countdown(let left):
            VStack(spacing: 20) {
                Text("\(left)").font(.system(size: 140, weight: .semibold, design: .serif)).monospacedDigit()
                Button("Cancel") { model.stop() }.buttonStyle(.bordered).controlSize(.large)
            }
            .shadow(radius: 8)
        case .recording:
            VStack {
                HStack(spacing: 8) {
                    Circle().fill(Theme.red).frame(width: 12, height: 12).accessibilityHidden(true)
                    Text("Recording \(clock(model.elapsed))").monospacedDigit()
                }
                .font(.headline)
                .padding(10)
                .background(.black.opacity(0.6), in: Capsule())
                Spacer()
                Button { model.stop() } label: { Text("Stop").font(.title2.weight(.semibold)).padding(.horizontal, 40).padding(.vertical, 10) }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.red)
                    .foregroundStyle(Theme.background)
            }
            .padding(20)
        case .saving:
            ProgressView("Saving").padding(20).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        case .setup:
            VStack {
                Spacer()
                // Large, so it can be read from the conductor's position.
                Text(advice)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(isReady ? Theme.emerald : Theme.text)
                    .padding(12)
                    .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(12)
        case .starting: ProgressView()
        case .refused, .failed: EmptyView()
        }
    }

    private var isReady: Bool { model.isReady && model.isSteady }

    private var advice: String {
        if !model.isSteady { return "Keep the phone still" }
        if let first = model.checks.first(where: { !$0.isGood }) { return first.text }
        return isReady ? "Ready" : "Looking for you"
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Record").font(.system(.title2, design: .serif))
                Spacer()
                Button("Close") { dismiss() }.frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
            switch model.phase {
            case .refused:
                message("Maestra needs the camera to record. You can allow it in Settings.") { Button("Open Settings") { Device.openSettings() } }
                Spacer()
            case .failed(let problem):
                message(problem) { Button("Try again") { Task { await model.open(front: front) } } }
                Spacer()
            default:
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        position
                        click
                        options
                        Label("The video and sound stay on this iPhone. Film only yourself, and check who else can be heard.", systemImage: "lock")
                            .font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                Button(action: record) {
                    Text(isReady ? "Start recording" : "Start anyway").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Theme.background)
                .disabled(model.phase != .setup || model.clickTest == .listening)
                .padding(16)
            }
        }
    }

    private func message(_ text: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).fixedSize(horizontal: false, vertical: true)
            action().frame(minHeight: 44)
        }
        .card()
        .padding(16)
    }

    private var position: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Position the phone").font(.headline)
            Text("On a tripod, sideways, at chest height and 3 to 5 metres in front of you, where a player would sit.")
                .font(.footnote).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            row(model.isSteady, model.isSteady ? "Phone is still" : "Keep the phone still")
            ForEach(model.checks) { row($0.isGood, $0.text) }
            if !model.hasMicrophone { row(false, "No sound: the microphone is not allowed in Settings") }
            if model.frameRate < 60 { row(false, "This camera records \(Int(model.frameRate)) frames a second, so beats are timed less exactly") }
        }
        .card()
    }

    private func row(_ isGood: Bool, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isGood ? Theme.emerald : Theme.orange)
                .accessibilityLabel(isGood ? "Good" : "To fix")
        }
        .font(.subheadline)
    }

    private var click: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Metronome").font(.headline)
            Picker("Metronome", selection: $use) { ForEach(ClickUse.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            if use == .off {
                Text("Choose Off for recorded music or a live band, so the click doesn't get in the way. Play music from another device or speaker.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            } else {
                Stepper(value: $tempo, in: ClickTrack.tempos) { Text("Tempo \(tempo)").monospacedDigit() }
                Slider(value: Binding(get: { Double(tempo) }, set: { tempo = Int($0.rounded()) }),
                       in: Double(ClickTrack.tempos.lowerBound)...Double(ClickTrack.tempos.upperBound)) { Text("Tempo") }
                Stepper(value: $beats, in: ClickTrack.bars) { Text("\(beats) beats in a bar").monospacedDigit() }
                Text(use == .countIn ? "One bar of clicks, then silence." : "One bar to count you in, then the click goes on. Maestra compares it with your gesture afterwards.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if use == .throughout { test }
            }
        }
        .card()
    }

    @ViewBuilder private var test: some View {
        if !model.hasMicrophone {
            row(false, "Early and late can't be measured without the microphone")
        } else {
            switch model.clickTest {
            case .untested, .listening: EmptyView()
            case .heard: row(true, "The microphone hears the click clearly")
            case .notHeard: row(false, "The click wasn't heard clearly. Turn the volume up, disconnect headphones or use a speaker near the phone")
            }
            Button(model.clickTest == .listening ? "Listening" : "Test the click") { model.testClick(track) }
                .disabled(model.clickTest == .listening || model.phase != .setup)
                .frame(minHeight: 44)
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 6) {
            choice("Camera", $front) {
                Text("Front").tag(true)
                Text("Back").tag(false)
            }
            choice("Dominant hand", $dominant) {
                Text("Right").tag(Side.right)
                Text("Left").tag(Side.left)
            }
            choice("Time to get in place", $delay) { ForEach([5, 10, 20], id: \.self) { Text("\($0) seconds").tag($0) } }
            choice("Stop after", $limit) {
                Text("1 minute").tag(60)
                Text("2 minutes").tag(120)
                Text("5 minutes").tag(300)
                Text("When I stop it").tag(0)
            }
            Label("Recordings stay in Maestra only. Save the ones you want to keep to Photos, or share them, after recording.", systemImage: "square.and.arrow.down")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Text("The front camera lets you see yourself and the advice from where you stand.")
                .font(.footnote).foregroundStyle(Theme.secondary)
        }
        .card()
    }

    private func choice<Value: Hashable>(_ title: String, _ value: Binding<Value>, @ViewBuilder _ values: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: value, content: values).labelsHidden()
        }
        .frame(minHeight: 44)
    }

    private func record() {
        model.record(track, use: use, delay: delay, limit: limit > 0 ? limit : nil, dominant: dominant) { recording in
            dismiss()
            onFinished(recording)
        }
    }
}
