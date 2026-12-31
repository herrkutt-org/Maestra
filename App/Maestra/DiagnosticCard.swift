import MaestraMotion
import MaestraSound
import MaestraStore
import SwiftUI

/// Makes a file that helps improve Maestra's results. Nothing leaves the phone unless the conductor shares it.
struct DiagnosticCard: View {
    let session: Session
    let video: URL
    let track: MotionTrack
    @EnvironmentObject private var store: SessionStore

    private enum Phase { case idle, working(Double), ready(URL), failed(String) }
    @State private var phase = Phase.idle
    @State private var note = ""
    @State private var includesScores = false
    @State private var task: Task<Void, Never>?
    @FocusState private var isTyping: Bool

    private var isWorking: Bool { if case .working = phase { return true } else { return false } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Diagnostic file").font(.system(.title3, design: .serif))
            Text("Makes a file you can send to whoever is improving Maestra. Nothing is sent unless you share it.")
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("What's in the file") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Included: the positions of your wrists, nose, ears, shoulders and hips in each frame, and your shoulder width, Maestra's results, the times and strength of sudden sounds, how strongly new sounds start 100 times a second if you compared with music, your app, iPhone and iOS versions, the video's length, size and frame rate, and your note.")
                    Text("Left out: the video, the sound itself, and your scores unless you include them below.")
                    Text("The file is named after this session, so rename the session first if its name is private.")
                }
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            }
            TextField("What looked wrong, and when? (optional)", text: $note, axis: .vertical)
                .lineLimit(2...6)
                .focused($isTyping)
                .padding(10)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                .disabled(isWorking)
            if let scores = store.assessments[session.id], !scores.isEmpty {
                Toggle("Include my scores and scoring notes", isOn: $includesScores).disabled(isWorking)
            }
            switch phase {
            case .idle:
                Button("Prepare file") { prepare() }.frame(minHeight: 44)
            case .working(let progress):
                Text("Preparing. Keep Maestra open.").foregroundStyle(Theme.secondary)
                ProgressView(value: progress)
                Button("Cancel") { reset() }.frame(minHeight: 44)
            case .ready(let url):
                Text(url.lastPathComponent).font(.footnote).foregroundStyle(Theme.secondary)
                ShareLink(item: url) { Label("Save or share", systemImage: "square.and.arrow.up") }.frame(minHeight: 44)
            case .failed(let message):
                Text(message).foregroundStyle(Theme.secondary)
                Button("Try again") { prepare() }.frame(minHeight: 44)
            }
        }
        .card()
        // A file made earlier would no longer match what is on screen.
        .onChange(of: note) { _, _ in reset() }
        .onChange(of: includesScores) { _, _ in reset() }
        .onChange(of: session.name) { _, _ in reset() }
        .onDisappear(perform: reset)
    }

    private func reset() {
        task?.cancel()
        task = nil
        if case .ready(let url) = phase { discard(url.deletingLastPathComponent()) }
        phase = .idle
    }

    private func prepare() {
        isTyping = false
        phase = .working(0)
        let session = session, video = video, track = track, note = note
        let record = store.sound(for: session), scores = includesScores ? store.assessments[session.id] : nil
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        task = Task {
            do {
                let info = try await Diagnostic.Video.read(video)
                var onsets: [ClickDetector.Onset]?, strength: MusicBeatDetector.Strength?, soundProblem: String?
                do {
                    onsets = try await ClickDetector().onsets(of: video) { @Sendable fraction in
                        Task { @MainActor in
                            if case .working(let shown) = phase, fraction - shown >= 0.02 { phase = .working(fraction) }
                        }
                    }
                    if record?.kind == .recordedMusic { strength = try await MusicBeatDetector().strength(of: video) }
                } catch {
                    // A silent video is still worth reporting.
                    try Task.checkCancellation()
                    soundProblem = error.localizedDescription
                }
                let heard = onsets, music = strength, trouble = soundProblem
                let url = try await Task.detached {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    return try Diagnostic(app: .current, video: info, dominant: session.dominant, track: track, soundRecord: record,
                                          onsets: heard, strength: music, soundProblem: trouble, note: note, assessment: scores)
                        .write(to: folder, sessionName: session.name)
                }.value
                if Task.isCancelled { discard(folder) } else { phase = .ready(url) }
            } catch {
                discard(folder)
                if !Task.isCancelled { phase = .failed(error.localizedDescription) }
            }
        }
    }

    private func discard(_ folder: URL) { try? FileManager.default.removeItem(at: folder) }
}

private extension Diagnostic.App {
    static var current: Self {
        var system = utsname()
        uname(&system)
        let device = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        func value(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "unknown" }
        return Self(version: value("CFBundleShortVersionString"), build: value("CFBundleVersion"), device: device,
                    system: ProcessInfo.processInfo.operatingSystemVersionString)
    }
}
