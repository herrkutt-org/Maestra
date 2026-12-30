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

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    switch importer.phase {
                    case .ready: setup
                    case .working(let label, let progress): working(label, progress)
                    case .failed(let message): failure(message)
                    }
                    if !store.sessions.isEmpty { sessions }
                    practice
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
        .alert("Something went wrong", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.problem ?? "")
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
            Button("Cancel") { importer.reset() }
        }
        .card()
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("That didn't work").font(.system(.title3, design: .serif))
            Text(message).foregroundStyle(Theme.secondary)
            Button("Try another video") { importer.reset() }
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

/// Minutes and seconds, such as 1:07.
func clock(_ seconds: Double) -> String {
    let whole = Int(seconds.rounded())
    return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
}
