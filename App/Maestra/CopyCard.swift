import MaestraStore
import SwiftUI

/// Reminds the conductor that a video recorded in Maestra exists nowhere else until it is saved or shared.
struct CopyCard: View {
    let session: Session
    let video: URL
    @EnvironmentObject private var store: SessionStore
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Save a copy of this video", systemImage: "exclamationmark.triangle").font(.headline)
            Text("This video is only in Maestra. It isn't in Photos or your backups, and deleting the app deletes it.")
                .fixedSize(horizontal: false, vertical: true)
            Button { save() } label: {
                Text(isSaving ? "Saving" : "Save to Photos").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Theme.background)
            .disabled(isSaving)
            if let problem { Text(problem).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 24) {
                ShareLink("Share", item: video)
                Button("I have a copy") { store.markCopied(session) }
            }
            .frame(minHeight: 44)
            Text("If you use iCloud Photos, a copy saved to Photos is uploaded to your iCloud.")
                .font(.footnote).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func save() {
        isSaving = true
        problem = nil
        Task {
            do {
                try await Device.saveToPhotos(video)
                store.markCopied(session)
            } catch {
                problem = error.localizedDescription
            }
            isSaving = false
        }
    }
}
