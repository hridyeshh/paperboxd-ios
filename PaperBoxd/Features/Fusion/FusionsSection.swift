import Combine
import SwiftUI

// Your side of Fusion: the model behind the profile's Fusions row, and the
// Create a Fusion sheet (AppFusion 01).

@MainActor
final class FusionsModel: ObservableObject {
    @Published private(set) var list = FusionList(invite: nil, fusions: [])
    @Published private(set) var loaded = false
    @Published private(set) var isCreating = false
    @Published var toast: String?

    func load() async {
        if let l: FusionList = try? await APIClient.shared.request(path: Endpoints.fusions, requiresAuth: true) {
            list = l
        }
        loaded = true
    }

    /// Returns the live link, making one if needed.
    func createInvite() async -> FusionInvite? {
        isCreating = true
        defer { isCreating = false }
        do {
            let inv: FusionInvite = try await APIClient.shared.request(
                path: Endpoints.fusionInvites, method: .post, requiresAuth: true
            )
            list = FusionList(invite: inv, fusions: list.fusions)
            toast = "Link made"
            return inv
        } catch {
            toast = (error as? APIError)?.errorDescription ?? "Couldn't make a link. Try again."
            return nil
        }
    }

    func cancel(_ invite: FusionInvite) async -> Bool {
        do {
            let _: Empty = try await APIClient.shared.request(
                path: Endpoints.fusionInvite(invite.token), method: .delete, requiresAuth: true
            )
            list = FusionList(invite: nil, fusions: list.fusions)
            return true
        } catch {
            toast = "Couldn't cancel the link"
            return false
        }
    }

    func copy(_ invite: FusionInvite) {
        UIPasteboard.general.string = invite.url
        toast = "Fusion link copied"
    }
}

// MARK: - Create a Fusion (01)

/// A large sheet: the pitch, then the single-use link with Copy, Share link
/// and Cancel link once it's made.
struct FusionCreateSheet: View {
    @ObservedObject var model: FusionsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BookSheetHeader(title: "Create a Fusion") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Two tastes.\nOne discovery.").cw(.title2).foregroundStyle(Color.ink)
                    Text("Send a link to one reader. When they open it and tap Fuse, Paperboxd puts your two shelves side by side.")
                        .cw(.callout).foregroundStyle(Color.ink2)
                    if let invite = model.list.invite {
                        link(invite)
                        note(days: invite.daysLeft)
                        if let url = URL(string: invite.url) {
                            ShareLink(item: url, message: Text("Fuse with me on Paperboxd")) {
                                Label("Share link", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                        }
                        CWLinkButton("Cancel link") {
                            Task { if await model.cancel(invite) { dismiss() } }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        note(days: 7)
                        Button(model.isCreating ? "Making your link…" : "Create a Fusion") {
                            Task { _ = await model.createInvite() }
                        }
                        .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true, loading: model.isCreating))
                        .disabled(model.isCreating || !model.loaded)
                    }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.cwOut(), value: model.list.invite?.token)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .cwToast($model.toast)
        .sensoryFeedback(.success, trigger: model.list.invite?.token) { old, new in old == nil && new != nil }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .task { if !model.loaded { await model.load() } }
    }

    /// `.fu-link`: the URL in mono on surface 2, with Copy.
    private func link(_ invite: FusionInvite) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "link").font(.system(size: 15, weight: .medium)).foregroundStyle(Color.ink).accessibilityHidden(true)
            Text(invite.url.replacingOccurrences(of: "https://", with: ""))
                .font(.geistMono(14, .medium, relativeTo: .callout)).foregroundStyle(Color.ink)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Copy") { model.copy(invite) }
                .buttonStyle(CWButtonStyle(kind: .paper, size: .sm))
                .accessibilityLabel("Copy Fusion link")
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(Color.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func note(days: Int) -> some View {
        Text("Single use · expires in \(days) \(days == 1 ? "day" : "days") · A Fusion is private until you share it")
            .cw(.footnote).foregroundStyle(Color.muted)
    }
}
