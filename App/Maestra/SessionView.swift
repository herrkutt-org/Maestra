import MaestraMotion
import MaestraStore
import SwiftUI

/// Everything known about one session, recalculated from its saved tracking.
struct SessionAnalysis {
    let track: MotionTrack
    let beats: BeatAnalysis
    let hands: HandRelationship
    let posture: PostureReport
    let size: GestureSize
    let pattern: BeatPattern
    /// First beats after the hand was still.
    let starts: [Double]

    init(_ track: MotionTrack, dominant: Side) {
        self.track = track
        beats = BeatDetector().analyse(track, hand: dominant)
        hands = HandComparator().analyse(track, dominant: dominant)
        posture = PostureAnalyser().analyse(track)
        size = GestureSizer().analyse(track, dominant: dominant, tempo: beats.tempo)
        pattern = PatternAnalyser().analyse(track, hand: dominant, beats: beats)
        starts = StartFinder().starts(in: track, hand: dominant, beats: beats.beats)
    }
}

struct SessionView: View {
    let session: Session
    @EnvironmentObject private var store: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var analysis: SessionAnalysis?
    @State private var problem: String?
    @State private var isRenaming = false
    @State private var isDeleting = false
    @State private var newName = ""

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(session.name).font(.system(.title, design: .serif).weight(.semibold))
                    if session.needsCopy { CopyCard(session: session, video: store.library.videoURL(for: session)) }
                    if let analysis {
                        SessionContent(session: session, analysis: analysis, video: store.library.videoURL(for: session), showVideo: {
                            withAnimation { scroll.scrollTo(SessionContent.videoID, anchor: .top) }
                        }, onTracked: { track in
                            let dominant = session.dominant
                            Task { self.analysis = await Task.detached { SessionAnalysis(track, dominant: dominant) }.value }
                        })
                    } else if let problem {
                        Text("This session could not be opened. \(problem)").foregroundStyle(Theme.secondary).card()
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(20)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .toolbar {
            Menu {
                Button { newName = session.name; isRenaming = true } label: { Label("Rename", systemImage: "pencil") }
                ShareLink(item: store.library.videoURL(for: session)) { Label("Share original video", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { isDeleting = true } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Label("Session options", systemImage: "ellipsis.circle")
            }
        }
        .alert("Rename session", isPresented: $isRenaming) {
            TextField("Name", text: $newName)
            Button("Save") { store.rename(session, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this session?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete session", role: .destructive) {
                dismiss()
                store.delete(session)
            }
        } message: {
            Text(session.needsCopy
                 ? "This video was recorded in Maestra, so this may be the only copy. Deleting it can't be undone."
                 : "This removes Maestra's copy of the video and its results. It can't be undone. Copies in Photos or elsewhere are not affected.")
        }
        .task {
            guard analysis == nil else { return }
            let library = store.library, session = session
            do {
                analysis = try await Task.detached {
                    SessionAnalysis(try library.track(for: session), dominant: session.dominant)
                }.value
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

private struct SessionContent: View {
    static let videoID = "video"
    let session: Session
    let analysis: SessionAnalysis
    let video: URL
    let showVideo: () -> Void
    let onTracked: (MotionTrack) -> Void
    @StateObject private var review: ReviewPlayer
    @State private var isScoring = false
    @State private var isShowingResult = false

    init(session: Session, analysis: SessionAnalysis, video: URL, showVideo: @escaping () -> Void,
         onTracked: @escaping (MotionTrack) -> Void) {
        self.onTracked = onTracked
        self.session = session
        self.analysis = analysis
        self.video = video
        self.showVideo = showVideo
        _review = StateObject(wrappedValue: ReviewPlayer(
            url: video, timeline: ReviewTimeline(track: analysis.track, beats: analysis.beats.beats), dominant: session.dominant))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ReviewPlayerView(review: review, track: analysis.track, beats: analysis.beats.beats)
                .id(Self.videoID)
            ScoreCard(session: session, onScore: { isScoring = true }, onResult: { isShowingResult = true })
            BeatCard(analysis: analysis.beats)
            PatternCard(pattern: analysis.pattern) { time in
                review.play(from: time)
                showVideo()
            }
            HandCard(hands: analysis.hands, duration: session.duration) { time in
                review.play(from: time)
                showVideo()
            }
            SizeCard(size: analysis.size, dominant: session.dominant) { time in
                review.play(from: time)
                showVideo()
            }
            if analysis.posture.hasBody {
                PostureCard(posture: analysis.posture, starts: analysis.starts) { time in
                    review.play(from: time)
                    showVideo()
                }
            } else {
                PostureUpdateCard(session: session, onUpdated: onTracked)
            }
            SoundCard(session: session, video: video, track: analysis.track, beats: analysis.beats) { time in
                review.play(from: time)
                showVideo()
            }
            quality
            ExportCard(video: video, track: analysis.track, beats: analysis.beats.beats, style: review.style)
            DiagnosticCard(session: session, video: video, track: analysis.track)
        }
        .onDisappear { review.pause() }
        .navigationDestination(isPresented: $isScoring) {
            ScoringView(session: session, analysis: analysis, review: review)
        }
        .navigationDestination(isPresented: $isShowingResult) {
            ResultView(session: session) { time in
                isShowingResult = false
                review.play(from: time)
                showVideo()
            }
        }
    }

    private var quality: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tracking quality").font(.system(.title3, design: .serif))
            row("Dominant hand", session.dominant, Theme.dominant)
            row("Non-dominant hand", session.dominant.opposite, Theme.nonDominant)
            Text("How much of the video each hand could be followed for. This is not a conducting score.")
                .font(.footnote).foregroundStyle(Theme.secondary)
        }
        .card()
    }

    private func row(_ title: String, _ side: Side, _ colour: Color) -> some View {
        HStack {
            Circle().fill(colour).frame(width: 12, height: 12).accessibilityHidden(true)
            Text("\(title) (\(side.rawValue))")
            Spacer()
            Text(analysis.track.trajectory(side).coverage, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Makes a copy of the video with the traces drawn in, for sharing.
private struct ExportCard: View {
    let video: URL
    let track: MotionTrack
    let beats: [Beat]
    let style: OverlayStyle

    private enum Phase { case idle, working, ready(URL), failed(String) }
    @State private var phase = Phase.idle
    /// Identifies the current request, so a copy made with earlier settings is thrown away.
    @State private var request = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share a traced copy").font(.system(.title3, design: .serif))
            switch phase {
            case .idle:
                Text("Makes a new video with the traces you have switched on. It includes the sound, so check for voices before you share it.").foregroundStyle(Theme.secondary)
                Button("Prepare video") { prepare() }
            case .working:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Preparing. Keep Maestra open.").foregroundStyle(Theme.secondary)
                }
            case .ready(let url):
                ShareLink(item: url) { Label("Save or share", systemImage: "square.and.arrow.up") }
            case .failed(let message):
                Text(message).foregroundStyle(Theme.secondary)
                Button("Try again") { prepare() }
            }
        }
        .card()
        .onChange(of: style) { _, _ in
            // The copy would no longer match what is on screen.
            cancel()
        }
        .onDisappear(perform: cancel)
    }

    private func cancel() {
        if case .ready(let url) = phase { discard(url) }
        request = UUID()
        phase = .idle
    }

    private func prepare() {
        phase = .working
        let current = UUID()
        request = current
        var exported = style
        exported.showsLegend = true
        let renderer = OverlayRenderer(track: track, style: exported, beats: beats)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        let destination = folder.appendingPathComponent("Maestra trace.mp4")
        Task {
            Device.keepAwake(true)
            defer { Device.keepAwake(false) }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try await renderer.export(video: video, to: destination)
                if request == current { phase = .ready(destination) } else { discard(destination) }
            } catch {
                discard(destination)
                if request == current { phase = .failed(error.localizedDescription) }
            }
        }
    }

    private func discard(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}
