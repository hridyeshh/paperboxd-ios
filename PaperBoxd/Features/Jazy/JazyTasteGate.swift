import SwiftUI

/// Scan & Know is gated on knowing the reader.
///
/// The scan's whole claim is "how well does this book fit *you*" — against an
/// empty shelf it has nothing to score with, so it reads as a random number.
/// Under `minimumShelf` books (bookshelf + TBR) the camera asks for a few books
/// first instead of producing a confident-looking guess.
enum JazyTaste {
    static let minimumShelf = 5

    /// Bookshelf total + TBR count. Nil when it could not be determined —
    /// callers must fail OPEN on nil: a network hiccup is not a reason to take
    /// a feature away.
    static func shelfSize(username: String?) async -> Int? {
        guard let username, !username.isEmpty else { return nil }

        // ponytail: a book on both the shelf and the TBR counts twice. The two
        // are near-disjoint in practice (TBR means not read yet) and this only
        // decides a soft nudge — union the ids if that ever proves wrong.
        async let shelf: BookshelfResponse? = try? await APIClient.shared.request(
            path: Endpoints.userBookshelf(username: username) + "?page=1&page_size=1",
            method: .get, requiresAuth: true
        )
        async let tbr: [TBRItem]? = try? await APIClient.shared.request(
            path: Endpoints.userTBR(username: username),
            method: .get, requiresAuth: true
        )

        let shelfCount = await shelf.map { Int($0.totalCount) }
        let tbrCount = await tbr?.count
        guard shelfCount != nil || tbrCount != nil else { return nil }
        return (shelfCount ?? 0) + (tbrCount ?? 0)
    }
}

/// The gate itself, as a native sheet: one line Jazy says, why, and the shelf
/// filling in cover colours. "Ask Jazy instead" closes it back to the label.
struct JazyTasteGateSheet: View {
    let shelfSize: Int
    let onDismiss: () -> Void

    private var remaining: Int { max(0, JazyTaste.minimumShelf - shelfSize) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text("Scan locked").cw(.label).foregroundStyle(Color.muted)
                    Spacer()
                    PipFace().pipSized(30).accessibilityHidden(true)
                }

                Text("Jazy works best when it knows your taste.")
                    .cw(.title2)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                Text("Scanning a cover scores it against what you already read. With \(shelfSize) book\(shelfSize == 1 ? "" : "s") on your shelf there is nothing to score against yet.")
                    .cw(.footnote)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                Rectangle().fill(Color.line).frame(height: 1).padding(.vertical, 16)

                HStack {
                    Text("Add \(remaining) more book\(remaining == 1 ? "" : "s")").foregroundStyle(Color.ink)
                    Spacer()
                    Text("\(shelfSize) / \(JazyTaste.minimumShelf)").foregroundStyle(Color.muted)
                }
                .cw(.label)

                // Shelf progress as spines; empty slots are hairline outlines.
                HStack(spacing: 4) {
                    ForEach(0..<JazyTaste.minimumShelf, id: \.self) { i in
                        let slot = RoundedRectangle(cornerRadius: 3, style: .continuous)
                        let filled = i < shelfSize
                        slot.fill(filled ? JazyShelfWall.palette[i % JazyShelfWall.palette.count] : .clear)
                            .overlay(slot.strokeBorder(filled ? Color.black.opacity(0.16) : Color.line2, lineWidth: filled ? 1 : 1.5))
                            .frame(height: 28)
                    }
                }
                .padding(.top, 10)
                .accessibilityHidden(true)

                Button("Ask Jazy instead", action: onDismiss)
                    .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                    .padding(.top, 20)

                Text("Vibe search needs no shelf — that one is open")
                    .cw(.label)
                    .foregroundStyle(Color.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }
}
