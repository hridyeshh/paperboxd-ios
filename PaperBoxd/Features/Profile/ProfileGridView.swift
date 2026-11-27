import SwiftUI

// AppProfile 01–05: Top 4, and the four tabs' content.

/// Four columns of covers, 10 apart, the way the board lays out every
/// profile grid.
private let profileColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

// MARK: - Top 4

struct FavouriteFourView: View {
    let books: [FavoriteBook]
    /// "Four books I love." on your own profile, "Omar's four." on others.
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top 4").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
            Text(title).cw(.footnote).foregroundStyle(Color.muted).padding(.top, -6)
            LazyVGrid(columns: profileColumns, spacing: 10) {
                ForEach(Array(books.prefix(4))) { fav in
                    NavigationLink(value: fav.bookID) {
                        GridCoverCell(url: fav.coverURL, title: fav.title)
                            .bookZoomSource(fav.bookID)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(fav.title)
                }
            }
        }
        .padding(.horizontal, CW.gutter)
    }
}

// MARK: - Bookshelf tab

struct ShelfGridView: View {
    let books: [BookWithStatus]
    let isLoading: Bool
    /// When set, caps the grid (the profile tab shows 4×3) and swaps infinite
    /// pagination for a Show more button. `nil` = full paginated grid.
    var limit: Int? = nil
    /// Pushed when "Show more" is tapped. A navigation *value*, not a
    /// closure setting state — see ShowMoreLink.
    var showMore: ProfileView.FullList? = nil
    var onAppearItem: (BookWithStatus) async -> Void

    var body: some View {
        if books.isEmpty && !isLoading {
            EmptyTabState(icon: "books.vertical", message: "No books read yet")
        } else {
            VStack(spacing: 16) {
                LazyVGrid(columns: profileColumns, spacing: 14) {
                    ForEach(limit.map { Array(books.prefix($0)) } ?? books) { item in
                        NavigationLink(value: item.id) {
                            VStack(spacing: 5) {
                                GridCoverCell(url: item.coverURL, title: item.title)
                                    .bookZoomSource(item.id)
                                if let r = item.rating, r > 0 { MiniStars(rating: r) }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.rating.map { "\(item.title), \($0) stars" } ?? item.title)
                        .onAppear {
                            if limit == nil { Task { await onAppearItem(item) } }
                        }
                    }
                    if isLoading { CoverSkeletons() }
                }
                if let limit, let showMore, books.count > limit {
                    ShowMoreLink(value: showMore)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 16)
        }
    }
}

/// Your stars under a shelf cover: 10 pt, ink.
private struct MiniStars: View {
    let rating: Int
    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= rating ? "star.fill" : "star")
                    .font(.system(size: 8))
                    .foregroundStyle(i <= rating ? Color.ink : Color.line2)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Six shimmering cover slots while a grid page loads.
private struct CoverSkeletons: View {
    var body: some View {
        ForEach(0..<8, id: \.self) { _ in
            RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                .fill(Color.surface2)
                .aspectRatio(2 / 3, contentMode: .fit)
                .pbShimmer()
        }
    }
}

// MARK: - Thoughts tab

struct DiaryListView: View {
    let entries: [DiaryEntry]
    let isLoading: Bool
    let viewerUsername: String?
    var onAppearItem: (DiaryEntry) async -> Void
    var onOpen: (DiaryEntry) -> Void
    var onContinue: (DiaryEntry) -> Void
    var onShare: (DiaryEntry) -> Void

    var body: some View {
        if entries.isEmpty && !isLoading {
            EmptyTabState(icon: "text.quote", message: "No thoughts yet")
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.rowKey) { idx, entry in
                    ThoughtRow(
                        entry: entry,
                        viewerUsername: viewerUsername,
                        onContinue: { onContinue(entry) },
                        onShare: { onShare(entry) }
                    )
                    .onTapGesture { onOpen(entry) }
                    .overlay(alignment: .top) {
                        if idx > 0 { Rectangle().fill(Color.line).frame(height: 1) }
                    }
                    .onAppear { Task { await onAppearItem(entry) } }
                }
                if isLoading { PBSpinner().padding(.vertical, 16) }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 8)
        }
    }
}

// MARK: - Lists tab

struct ListsTabView: View {
    let ownLists: [ReadingList]
    let savedLists: [ReadingList]
    var isOwnProfile: Bool = false
    var username: String = ""
    var onCreate: () -> Void = {}

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if ownLists.isEmpty && savedLists.isEmpty && !isOwnProfile {
                EmptyTabState(icon: "list.bullet", message: "No lists yet")
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(ownLists) { listLink($0) }
                    if isOwnProfile { newListTile }
                }
                if !savedLists.isEmpty {
                    Text("Saved").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(savedLists) { listLink($0) }
                    }
                }
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 16)
    }

    private func listLink(_ list: ReadingList) -> some View {
        NavigationLink(value: ListNav(listId: list.id, username: list.username)) {
            ListCollageCard(list: list)
        }
        .buttonStyle(.plain)
    }

    private var newListTile: some View {
        Button(action: onCreate) {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(Image(systemName: "plus").font(.system(size: 22)).foregroundStyle(Color.muted))
                caption("New list", "Collect anything")
            }
        }
        .buttonStyle(.plain)
    }
}

/// A list as a collage of its first four covers, then name and meta.
struct ListCollageCard: View {
    let list: ReadingList

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ListCollage(urls: list.coverURLs)
            caption(list.title, (list.isPrivate ? "Private · " : "") + "\(list.bookCount) books")
        }
        .accessibilityElement(children: .combine)
    }
}

private func caption(_ title: String, _ meta: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.geist(14, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(1)
        Text(meta).font(.geist(12, relativeTo: .caption)).foregroundStyle(Color.muted).lineLimit(1)
    }
}

// MARK: - TBR tab

struct TBRGridView: View {
    let items: [TBRItem]
    var isLoading: Bool = false
    var emptyMessage: String = "Nothing on the TBR list"
    /// Same semantics as `ShelfGridView.limit`.
    var limit: Int? = nil
    /// Pushed when "Show more" is tapped (see ShowMoreLink).
    var showMore: ProfileView.FullList? = nil

    var body: some View {
        if items.isEmpty && !isLoading {
            EmptyTabState(icon: "bookmark", message: emptyMessage)
        } else {
            VStack(spacing: 16) {
                LazyVGrid(columns: profileColumns, spacing: 14) {
                    ForEach(limit.map { Array(items.prefix($0)) } ?? items) { item in
                        NavigationLink(value: item.bookID) {
                            GridCoverCell(url: item.book.coverURL, title: item.book.title)
                                .bookZoomSource(item.bookID)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.book.title)
                    }
                    if isLoading { CoverSkeletons() }
                }
                if let limit, let showMore, items.count > limit {
                    ShowMoreLink(value: showMore)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 16)
        }
    }
}

/// "Show more" as a navigation value rather than a state flag.
///
/// It used to set `@State fullList`, which drove a
/// `navigationDestination(item:)`. That does not survive a value push made
/// from inside the pushed page: tapping a book in the full TBR grid appended
/// the book to the stack, and the item-based destination then re-pushed the
/// grid on top of it — so the reader saw the TBR list again and found the
/// book underneath it on back. One push mechanism per stack fixes it.
struct ShowMoreLink<V: Hashable>: View {
    let value: V

    var body: some View {
        NavigationLink(value: value) { Text("Show more") }
            .buttonStyle(CWButtonStyle(kind: .line, size: .md, fullWidth: true))
    }
}

// MARK: - Shared helpers

struct GridCoverCell: View {
    let url: String?
    /// For the typeset fallback when the image is missing.
    var title = ""
    var author: String? = nil
    var body: some View {
        GeometryReader { geo in
            BookCoverView(url: url, width: geo.size.width, cornerRadius: CW.coverRadius, title: title, author: author)
        }
        .aspectRatio(2/3, contentMode: .fit)
    }
}

/// An empty tab or grid: a quiet glyph and one line.
struct EmptyTabState: View {
    let icon: String
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            Text(message).cw(.callout).foregroundStyle(Color.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .padding(.horizontal, CW.gutter)
    }
}
