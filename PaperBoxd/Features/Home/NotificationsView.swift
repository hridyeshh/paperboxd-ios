import SwiftUI

/// Updates, from the Home bell (AppHome 06): a large sheet with follow
/// requests first (answered in place), then friends' activity with the book
/// on the right. A Fusion row opens the Fusion story.
struct NotificationsView: View {
    let activities: [FriendActivity]
    let user: User
    var followRequests: [FollowRequestUser] = []
    var onRespondToRequest: (String, Bool) -> Void = { _, _ in }
    var title = "Updates"

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @State private var path = NavigationPath()

    /// This is a feed of people you follow — never surface your own actions
    /// (e.g. liking your own diary entry).
    private var visibleActivities: [FriendActivity] {
        activities.filter { $0.userID != user.id }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack {
                    Text(title).cw(.title3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 16)
                .padding(.bottom, 6)

                if visibleActivities.isEmpty && followRequests.isEmpty {
                    Spacer()
                    CalmState(.empty(title: "No updates yet", message: "Follow people to see their reading activity here."))
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            // Requests sit above the feed: they need an answer,
                            // the rest is only news.
                            if !followRequests.isEmpty {
                                label("Follow requests").padding(.top, 10)
                                ForEach(followRequests) { requestRow($0) }
                                if !visibleActivities.isEmpty {
                                    Rectangle().fill(Color.line).frame(height: 1).padding(.leading, CW.gutter)
                                }
                            }
                            if !visibleActivities.isEmpty {
                                label("Activity").padding(.top, 14)
                                ForEach(visibleActivities) { row($0) }
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color.surface)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { bookId in
                BookDetailView(bookId: bookId, user: user)
            }
            .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    private func label(_ text: String) -> some View {
        Text(text).cw(.label).foregroundStyle(Color.muted).padding(.horizontal, CW.gutter).padding(.bottom, 2)
    }

    private func requestRow(_ request: FollowRequestUser) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AvatarView(url: request.avatarURL, size: 40, name: request.name.isEmpty ? request.username : request.name)
            VStack(alignment: .leading, spacing: 8) {
                (Text("@\(request.username)").foregroundColor(.ink).fontWeight(.semibold)
                 + Text(" wants to follow you").foregroundColor(.muted))
                    .font(.geist(13, relativeTo: .footnote))
                HStack(spacing: 8) {
                    Button("Confirm") { onRespondToRequest(request.username, true) }
                        .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                    Button("Decline") { onRespondToRequest(request.username, false) }
                        .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
    }

    private func row(_ a: FriendActivity) -> some View {
        Button {
            if a.activityType == "fusion_joined", let id = a.metadata?.fusionID {
                // The Fusion covers the tabs, so this sheet has to go first.
                dismiss()
                let name = a.displayName
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    appState.fusionRoute = .fusion(id: id, introFrom: name)
                }
            } else if let bookId = a.bookID {
                path.append(bookId)
            }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                AvatarView(url: a.avatarURL, size: 40, name: a.name.isEmpty ? a.username : a.name)
                VStack(alignment: .leading, spacing: 2) {
                    (Text(a.displayName).foregroundColor(.ink).fontWeight(.semibold)
                     + Text(" \(a.verbPhrase)").foregroundColor(.muted)
                     + Text(a.objectTitle.map { " \($0)" } ?? "").foregroundColor(.muted))
                        .font(.geist(13, relativeTo: .footnote))
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    Text(a.relativeTime)
                        .font(.geistMono(12, relativeTo: .caption))
                        .foregroundStyle(Color.muted)
                }
                Spacer(minLength: 8)
                if a.activityType == "fusion_joined" {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.onInk)
                        .frame(width: 30, height: 22)
                        .background(Color.ink, in: Capsule())
                        .padding(.top, 6)
                } else if a.bookID != nil {
                    BookCoverView(url: a.bookCover, width: 36, cornerRadius: 3, title: a.objectTitle ?? "")
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(a.bookID == nil && a.metadata?.fusionID == nil)
    }
}
