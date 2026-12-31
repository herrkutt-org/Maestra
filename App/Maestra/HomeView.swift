import MaestraMotion
import MaestraRubric
import MaestraStore
import PhotosUI
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: SessionStore
    @StateObject private var importer = ImportModel()
    @AppStorage("dominantHand") private var dominant = Side.right
    @State private var selection: PhotosPickerItem?
    @State private var path: [UUID] = []
    @State private var isRecording = false
    @State private var unwanted: Recording?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    switch importer.phase {
                    case .ready:
                        setup
                        waiting
                    case .working(let label, let progress): working(label, progress)
                    case .failed(let message):
                        failure(message)
                        waiting
                    }
                    if !store.sessions.isEmpty { sessions }
                    practice
                    Text("Maestra \(Self.version)").font(.footnote).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity)
                }
                .padding(20)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .foregroundStyle(Theme.text)
            .navigationDestination(for: UUID.self) { id in
                if let session = store.session(id) { SessionView(session: session) }
            }
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            importer.start(item, dominant: dominant, store: store) { path = [$0.id] }
            selection = nil
        }
        .fullScreenCover(isPresented: $isRecording, onDismiss: store.refreshRecordings) {
            RecordView(box: store.box) { analyse($0) }
        }
        .confirmationDialog("Delete this recording?", isPresented: Binding(get: { unwanted != nil }, set: { if !$0 { unwanted = nil } }), titleVisibility: .visible, presenting: unwanted) { recording in
            Button("Delete recording", role: .destructive) { store.remove(recording) }
        } message: { _ in
            Text("This may be the only copy. To keep it, share it first. Deleting can't be undone.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.problem ?? "")
        }
    }

    private static let version: String = {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }()

    private func analyse(_ recording: Recording) {
        importer.start(recording, store: store) { path = [$0.id] }
    }

    /// Recordings that were cancelled or interrupted before they were saved. Each may be the only copy.
    @ViewBuilder private var waiting: some View {
        ForEach(store.recordings) { recording in
            VStack(alignment: .leading, spacing: 12) {
                Text("Recording not analysed yet").font(.headline)
                Text(recording.createdAt.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(Theme.secondary)
                Text("This video is only in Maestra until you share or save it.").font(.footnote).foregroundStyle(Theme.secondary)
                HStack(spacing: 24) {
                    Button("Analyse") { analyse(recording) }
                    ShareLink("Share", item: store.box.video(for: recording))
                    Button("Delete", role: .destructive) { unwanted = recording }
                }
                .frame(minHeight: 44)
            }
            .card()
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
            Text("New session").font(.system(.title2, design: .serif))
            Text("Record yourself conducting, or choose a video filmed from the front with both hands in view.")
                .foregroundStyle(Theme.secondary)
            Picker("Dominant hand", selection: $dominant) {
                Text("Right-handed").tag(Side.right)
                Text("Left-handed").tag(Side.left)
            }
            .pickerStyle(.segmented)
            Button { isRecording = true } label: {
                Text("Record").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Theme.background)
            PhotosPicker(selection: $selection, matching: .videos) {
                Text("Choose a video").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            Label("Videos stay on this iPhone and are left out of backups.", systemImage: "lock")
                .font(.footnote).foregroundStyle(Theme.secondary)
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
            Button("Cancel") {
                importer.reset()
                store.refreshRecordings()
            }
        }
        .card()
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("That didn't work").font(.system(.title3, design: .serif))
            Text(message).foregroundStyle(Theme.secondary)
            Button("Back") { importer.reset() }
        }
        .card()
    }

    private var practice: some View {
        NavigationLink { PracticeView() } label: {
            HStack {
                Label("Practice exercises", systemImage: "figure.mind.and.body").font(.headline)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var sessions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saved sessions").font(.system(.title2, design: .serif))
            ForEach(store.sessions) { session in
                NavigationLink(value: session.id) { SessionRow(session: session, bytes: store.library.size(of: session), result: store.assessments[session.id]?.result) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct SessionRow: View {
    let session: Session
    let bytes: Int
    let result: AssessmentResult?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.name).font(.headline).lineLimit(2)
                Text("\(session.createdAt.formatted(date: .abbreviated, time: .omitted)) · \(clock(session.duration)) · \(Int64(bytes).formatted(.byteCount(style: .file)))")
                    .font(.footnote).foregroundStyle(Theme.secondary)
                if session.needsCopy {
                    Label("Only in Maestra. Open to save a copy", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.gold)
                }
                if let overall = result?.overall, let level = result?.overallLevel {
                    LevelLabel(level: level, text: "Self-assessment \(overall)% · \(level.title)").font(.footnote)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Theme.secondary).accessibilityHidden(true)
        }
        .card()
        .contentShape(Rectangle())
    }
}

func percent(_ fraction: Double) -> String { fraction.formatted(.percent.precision(.fractionLength(0))) }

/// Minutes and seconds, such as 1:07.
func clock(_ seconds: Double) -> String {
    let whole = Int(seconds.rounded())
    return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
}
