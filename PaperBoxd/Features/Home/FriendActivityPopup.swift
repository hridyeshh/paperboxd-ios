import SwiftUI

/// What a friend did with a book (AppHome 07): a medium sheet with the cover
/// lifted, Open book and Message.
///
/// The activity payload carries only the book's id and title (see
/// `FriendActivity`), so the cover, author line and rating are fetched on open.
/// The title already in the activity fills the gap while that request is in
/// flight, which keeps the sheet useful even if the fetch fails.
struct FriendActivityPopup: View {
    let activity: FriendActivity
    var onOpenBook: (String) -> Void
    var onMessage: () -> Void

    @State private var book: Book?
    @State private var isLoading = true

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Between covers.").cw(.label).foregroundStyle(Color.muted)
                HStack(spacing: 8) {
                    AvatarView(url: activity.avatarURL, size: 28, name: activity.name.isEmpty ? activity.username : activity.name)
                    (Text(activity.displayName).fontWeight(.semibold) + Text(" \(activity.verbPhrase)"))
                        .cw(.callout)
                        .foregroundStyle(Color.ink)
                }
                .padding(.top, 6)

                BookCoverView(url: book?.coverURL ?? activity.bookCover, width: 132, cornerRadius: 3,
                              title: book?.title ?? activity.objectTitle ?? "", author: book?.authorLine, lifted: true)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                Text(book?.title ?? activity.objectTitle ?? "This book")
                    .cw(.title2)
                    .foregroundStyle(Color.ink)
                if let byline {
                    Text(byline).cw(.callout).foregroundStyle(Color.muted)
                } else if isLoading {
                    Capsule().fill(Color.surface2).frame(width: 140, height: 12).pbShimmer().clipShape(Capsule())
                }

                VStack(spacing: 8) {
                    if let id = activity.bookID {
                        Button { onOpenBook(id) } label: {
                            HStack(spacing: 6) { Text("Open book"); Image(systemName: "arrow.right") }
                        }
                        .buttonStyle(CWButtonStyle(kind: .ink, size: .lg, fullWidth: true))
                    }
                    Button("Message \(activity.displayName)", action: onMessage)
                        .buttonStyle(CWButtonStyle(kind: .line, size: .lg, fullWidth: true))
                }
                .padding(.top, 14)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .task {
            guard let id = activity.bookID else { isLoading = false; return }
            book = try? await APIClient.shared.request(
                path: Endpoints.book(id),
                method: .get,
                requiresAuth: true
            )
            isLoading = false
        }
    }

    /// "Andy Weir · ★ 4.5 avg"
    private var byline: String? {
        let parts = [book?.authorLine, book?.averageRating.map { String(format: "★ %.1f avg", $0) }]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
