import SwiftUI

// MARK: - Navigation

/// Value pushed onto the profile NavigationStack to open a list. Distinct type
/// so it doesn't collide with the `String` bookId destination.
struct ListNav: Hashable {
    let listId: String
    let username: String
}

// MARK: - Detail response

struct ListDetailResponse: Decodable {
    let id: String
    let username: String
    let title: String
    let description: String?
    let isPrivate: Bool
    let bookCount: Int64
    let saveCount: Int64
    let canEdit: Bool
    let books: [Book]

    enum CodingKeys: String, CodingKey {
        case id, username, title, description, books
        case isPrivate = "is_private"
        case bookCount = "book_count"
        case saveCount = "save_count"
        case canEdit = "can_edit"
    }
}

// MARK: - Detail view

/// AppLists 02 and 04: the web list's warm band with its first four covers
/// fanned out, then the books ranked in mono. An empty list keeps the band,
/// shows three slots and one way forward.
struct ListDetailView: View {
    let nav: ListNav
    let viewer: User

    @State private var detail: ListDetailResponse?
    @State private var failed = false
    @State private var showSend = false
    @State private var showAddBooks = false
    @State private var scrolled = false

    private static let band = Color(rgb: 0x3F3A2F)
    private static let soft = Color(rgb: 0xDAD5CA)
    private static let onBand = Color(rgb: 0xF6F4EE)

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let detail {
                    hero(detail)
                    if detail.books.isEmpty { empty(detail) } else { ranked(detail) }
                } else if failed {
                    CalmState(.error(message: "Couldn't load this list") { Task { await load() } })
                        .padding(CW.gutter)
                } else {
                    skeleton
                }
            }
            .padding(.bottom, 48)
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 220
        } action: { _, past in
            withAnimation(.cwOut(CW.d2)) { scrolled = past }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(scrolled ? (detail?.title ?? "") : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(scrolled || failed ? Color.paper : Self.band, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(scrolled || failed ? .light : .dark, for: .navigationBar)
        .toolbar {
            if detail != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSend = true } label: { Image(systemName: "paperplane") }
                        .accessibilityLabel("Send on Paperboxd")
                }
            }
        }
        .sheet(isPresented: $showSend) {
            SendSheetView(attachment: AttachmentRef(kind: AttachKind.list, refID: nav.listId))
        }
        .sheet(isPresented: $showAddBooks, onDismiss: { Task { await load() } }) {
            AddBooksSheet(username: nav.username, listId: nav.listId,
                          existing: Set(detail?.books.map(\.id) ?? []))
        }
        .task { if detail == nil { await load() } }
    }

    // MARK: - Band

    private func hero(_ d: ListDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !d.books.isEmpty {
                BookFan(books: d.books, width: 92, angles: [-12, -4, 4, 11], step: 62)
                    .padding(.bottom, 16)
            }
            Text(d.isPrivate ? "Private list" : "List").cw(.label).foregroundStyle(Self.soft)
            Text(d.title)
                .cw(.title1)
                .foregroundStyle(Self.onBand)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            if let desc = d.description, !desc.isEmpty {
                Text(desc).cw(.footnote).foregroundStyle(Self.soft).padding(.top, 6)
            }
            Text(meta(d)).cw(.footnote).foregroundStyle(Self.soft).padding(.top, 10)
            if d.canEdit && !d.books.isEmpty {
                Button { showAddBooks = true } label: { Label("Add books", systemImage: "plus") }
                    .buttonStyle(BandLineButton())
                    .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .background(Self.band)
        .environment(\.colorScheme, .dark)
    }

    private func meta(_ d: ListDetailResponse) -> String {
        let owner = d.username.lowercased() == viewer.username?.lowercased() ? "You" : "@\(d.username)"
        var parts = [owner, "\(d.bookCount) \(d.bookCount == 1 ? "book" : "books")"]
        if d.saveCount > 0 { parts.append("\(d.saveCount) \(d.saveCount == 1 ? "save" : "saves")") }
        return parts.joined(separator: " · ")
    }

    // MARK: - Ranked (02)

    private func ranked(_ d: ListDetailResponse) -> some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(Array(d.books.enumerated()), id: \.element.id) { i, book in
                NavigationLink(value: book.id) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "%02d", i + 1))
                            .font(.geistMono(12, .medium, relativeTo: .caption))
                            .foregroundStyle(Color.muted)
                        GridCoverCell(url: book.coverURL, title: book.title, author: book.authorLine)
                            .bookZoomSource(book.id)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(i + 1). \(book.title)")
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 16)
    }

    // MARK: - Empty (04)

    private func empty(_ d: ListDetailResponse) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                        .strokeBorder(Color.line2, lineWidth: 1.5)
                        .frame(width: 56, height: 84)
                        .overlay { if i == 0 { Image(systemName: "plus").foregroundStyle(Color.muted) } }
                }
            }
            .accessibilityHidden(true)
            Text("No books in this list yet").cw(.title3).foregroundStyle(Color.ink)
            if d.canEdit {
                Button { showAddBooks = true } label: { Label("Add books", systemImage: "plus") }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
    }

    // MARK: - Loading

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.12)).frame(width: 60, height: 11)
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.12)).frame(width: 220, height: 28)
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.12)).frame(width: 260, height: 13)
            }
            .pbShimmer()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 8)
            .padding(.bottom, 22)
            .background(Self.band)
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(0..<6, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: CW.coverRadius).fill(Color.surface2)
                        .aspectRatio(2 / 3, contentMode: .fit).pbShimmer()
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 34)
        }
        .accessibilityLabel("Loading")
    }

    private func load() async {
        failed = false
        do {
            let resp = try await ListService.detail(nav.username, nav.listId)
            withAnimation(.cwOut(CW.d2)) { detail = resp }
        } catch {
            if detail == nil { failed = true }
        }
    }
}

/// `.ls-hero .a-btn.ln`: a 36 pt capsule outlined in band text at 40%.
private struct BandLineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(14, .semibold, relativeTo: .subheadline))
            .foregroundStyle(Color(rgb: 0xF6F4EE))
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .overlay(Capsule().strokeBorder(Color(rgb: 0xF6F4EE).opacity(0.4), lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .frame(minHeight: 44)
    }
}
