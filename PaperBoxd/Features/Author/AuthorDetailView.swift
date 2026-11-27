import SwiftUI

// MARK: - Navigation

/// Value pushed onto a NavigationStack to open an author. A distinct type so it
/// doesn't collide with the `String` bookId destination every stack registers.
struct AuthorNav: Hashable {
    let name: String
}

// MARK: - Responses

/// GET /api/v1/authors/info — Wikipedia-backed, cached 24h server-side.
struct AuthorInfoResponse: Decodable {
    let found: Bool
    let name: String
    let description: String?
    let extract: String
    let photoURL: String
    let wikipediaURL: String

    enum CodingKeys: String, CodingKey {
        case found, name, description, extract
        case photoURL = "photo_url"
        case wikipediaURL = "wikipedia_url"
    }
}

// MARK: - Detail view

/// AppAuthor 01–03: the web's dark author band (portrait, or a fan of their
/// most-read covers), honest stats in mono, the Wikipedia blurb clamped to
/// three lines, then every book Paperboxd holds by them.
struct AuthorDetailView: View {
    let nav: AuthorNav

    @State private var info: AuthorInfoResponse?
    @State private var books: [Book] = []
    @State private var isLoading = true
    @State private var expanded = false
    @State private var newest = false
    @State private var scrolled = false

    private static let band = Color(rgb: 0x2A2320)
    private static let soft = Color(rgb: 0xD6D2CB)
    private static let onBand = Color(rgb: 0xF6F6F4)
    private static let limit = 30

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                if isLoading {
                    skeleton
                } else {
                    about
                    booksSection
                }
            }
            .padding(.bottom, 48)
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 240
        } action: { _, past in
            withAnimation(.cwOut(CW.d2)) { scrolled = past }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(scrolled ? displayName : "")
        .navigationBarTitleDisplayMode(.inline)
        // The bar wears the band until the band scrolls away, as on Book.
        .toolbarBackground(scrolled ? Color.paper : Self.band, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(scrolled ? .light : .dark, for: .navigationBar)
        .toolbar {
            if let url = shareURL {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share")
                }
            }
        }
        .task { if isLoading { await load() } }
    }

    private var displayName: String {
        if let info, !info.name.isEmpty { return info.name }
        return nav.name
    }

    private var shareURL: URL? {
        nav.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            .flatMap { URL(string: "https://paperboxd.in/authors/\($0)") }
    }

    // MARK: - Band

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Author").cw(.label).foregroundStyle(Self.soft)
            Text(displayName)
                .font(.geist(38, .semibold, relativeTo: .largeTitle))
                .tracking(-0.045 * 38)
                .foregroundStyle(Self.onBand)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
            if isLoading {
                skeletonLine(width: 260, height: 13).padding(.top, 12).opacity(0.25)
            } else {
                if let d = info?.description, !d.isEmpty {
                    Text(d).cw(.footnote).foregroundStyle(Self.soft).padding(.top, 8)
                }
                if !books.isEmpty { stats.padding(.top, 14) }
            }
            portraitOrFan.padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .background(Self.band)
        .environment(\.colorScheme, .dark)
    }

    /// Books (30+ when the page is full), reads across them, and the mean of
    /// their ratings. A stat with no data is left out, never shown as 0.
    private var stats: some View {
        let reads = books.reduce(0) { $0 + ($1.paperboxdStats?.totalReads ?? 0) }
        let ratings = books.compactMap(\.averageRating).filter { $0 > 0 }
        let count = books.count >= Self.limit ? "\(Self.limit)+" : "\(books.count)"
        return HStack(alignment: .top, spacing: 22) {
            stat(count, books.count == 1 ? "book" : "books")
            if reads > 0 { stat(reads.formatted(), "reads on Paperboxd") }
            if !ratings.isEmpty {
                stat((ratings.reduce(0, +) / Double(ratings.count)).formatted(.number.precision(.fractionLength(1))), "average")
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.geistMono(20, .semibold, relativeTo: .title3)).monospacedDigit().foregroundStyle(Self.onBand)
            Text(label).font(.geist(12, relativeTo: .caption)).foregroundStyle(Self.soft)
        }
        .accessibilityElement(children: .combine)
    }

    /// A free Wikipedia portrait when there is one; otherwise the three
    /// most-read covers fan in (Deal, 60 ms stagger).
    @ViewBuilder
    private var portraitOrFan: some View {
        if let url = info?.photoURL, !url.isEmpty, let imageURL = URL(string: url) {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                case .failure: Color.white.opacity(0.08)
                default: Color.white.opacity(0.08).pbShimmer()
                }
            }
            .frame(width: 132, height: 176)
            .clipShape(RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Portrait of \(displayName)")
        } else if !isLoading && books.isEmpty {
            EmptyView()
        } else {
            BookFan(books: fanBooks, width: CW.coverL, angles: [-12, -3, 7], step: 65)
        }
    }

    private var fanBooks: [Book] {
        books.enumerated()
            .sorted { ($0.element.paperboxdStats?.totalReads ?? 0, -$0.offset) > ($1.element.paperboxdStats?.totalReads ?? 0, -$1.offset) }
            .prefix(3).map(\.element)
    }

    // MARK: - About

    @ViewBuilder
    private var about: some View {
        if let extract = info?.extract, !extract.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(extract)
                    .cw(.callout)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(expanded ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                if extract.count > 160 {
                    Button(expanded ? "Show less" : "Read more") {
                        withAnimation(.cwOut(CW.d2)) { expanded.toggle() }
                    }
                    .font(.geist(14, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                    .frame(minHeight: 44)
                }
                if let url = URL(string: info?.wikipediaURL ?? ""), !(info?.wikipediaURL.isEmpty ?? true) {
                    Link("From Wikipedia", destination: url).cw(.footnote).foregroundStyle(Color.muted)
                } else {
                    Text("From Wikipedia").cw(.footnote).foregroundStyle(Color.muted)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
        }
    }

    // MARK: - Books

    @ViewBuilder
    private var booksSection: some View {
        if books.isEmpty {
            EmptyTabState(icon: "books.vertical", message: "No books by \(displayName) yet")
        } else {
            HStack(alignment: .firstTextBaseline) {
                (Text("Books ") + Text("\(books.count)").font(.geistMono(17, .medium, relativeTo: .title3)).foregroundColor(.muted))
                    .cw(.title3).foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                CWChip(title: "Popular", isOn: !newest) { newest = false }
                CWChip(title: "Newest", isOn: newest) { newest = true }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 24)
            .padding(.bottom, 8)

            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(sortedBooks) { book in
                    NavigationLink(value: book.id) {
                        GridCoverCell(url: book.coverURL, title: book.title, author: book.authorLine)
                            .bookZoomSource(book.id)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, CW.gutter)
        }
    }

    /// Popular is the server's order (most viewed); Newest sorts the ISO-ish
    /// published dates, undated books last.
    private var sortedBooks: [Book] {
        guard newest else { return books }
        return books.sorted { ($0.volumeInfo.publishedDate ?? "") > ($1.volumeInfo.publishedDate ?? "") }
    }

    // MARK: - Loading (03)

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 10) {
            skeletonLine(width: nil, height: 13)
            skeletonLine(width: nil, height: 13)
            skeletonLine(width: 220, height: 13)
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(0..<6, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                        .fill(Color.surface2)
                        .aspectRatio(2 / 3, contentMode: .fit)
                        .pbShimmer()
                }
            }
            .padding(.top, 20)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 20)
        .accessibilityLabel("Loading")
    }

    private func skeletonLine(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color.surface2)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .pbShimmer()
    }

    private func load() async {
        async let infoTask: AuthorInfoResponse? = try? await APIClient.shared.request(
            path: Endpoints.authorInfo(name: nav.name),
            method: .get,
            requiresAuth: false
        )
        async let booksTask: BookListResponse? = try? await APIClient.shared.request(
            path: Endpoints.booksByAuthor(name: nav.name, limit: Self.limit),
            method: .get,
            requiresAuth: false
        )
        let loaded = await infoTask
        let items = (await booksTask)?.items ?? []
        withAnimation(.cwOut(CW.d3)) {
            info = (loaded?.found ?? false) ? loaded : nil
            books = items
            isLoading = false
        }
    }
}

// MARK: - Fan

/// Covers fanned and centred, dealt in with a 60 ms stagger: the Author
/// band's three, a List band's four.
struct BookFan: View {
    let books: [Book]
    let width: CGFloat
    let angles: [Double]
    /// Distance between neighbouring covers' centres.
    let step: CGFloat

    @State private var dealt = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let n = min(books.count, angles.count)
        ZStack {
            ForEach(0..<n, id: \.self) { i in
                BookCoverView(url: books[i].coverURL, width: width, cornerRadius: CW.coverRadius,
                              title: books[i].title, author: books[i].authorLine, lifted: true)
                    .rotationEffect(.degrees(dealt || reduceMotion ? angles[i] : 0))
                    .offset(x: (CGFloat(i) - CGFloat(n - 1) / 2) * step, y: dealt || reduceMotion ? 0 : 28)
                    .opacity(dealt ? 1 : 0)
                    .animation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(CW.d4).delay(Double(i) * 0.06), value: dealt)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: width * 1.5 + 24)
        .accessibilityHidden(true)
        .onAppear { dealt = true }
    }
}
