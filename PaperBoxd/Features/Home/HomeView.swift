import SwiftUI

/// AppHome: the greeting, what you're reading on its own cover's colour, your
/// people, then shelves of covers. Native bar; Pip floats above the tab bar.
struct HomeView: View {
    let user: User
    @StateObject private var viewModel: HomeViewModel
    @State private var showNotifications = false
    @State private var showWrite = false
    @State private var previewActivity: FriendActivity?
    /// "Message" in the friend sheet: the chat opens once the sheet is gone.
    @State private var chatAfterPreview: String?
    @State private var chatUsername = ""
    @State private var showChat = false
    @State private var path = NavigationPath()
    @State private var scrolled = false
    @Environment(\.selectTab) private var selectTab
    @Environment(\.openJazy) private var openJazy

    init(user: User) {
        self.user = user
        _viewModel = StateObject(wrappedValue: HomeViewModel(user: user))
    }

    #if DEBUG
    init(preview viewModel: HomeViewModel) {
        self.user = viewModel.user
        _viewModel = StateObject(wrappedValue: viewModel)
    }
    #endif

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    greeting
                    if viewModel.isLoading {
                        HomeSkeleton()
                    } else {
                        feed
                    }
                }
                .padding(.bottom, 32)
            }
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top > 52
            } action: { _, past in
                scrolled = past
            }
            .refreshable { await viewModel.refresh() }
            .minimizesDockOnScroll()
            .background(Color.paper)
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The greeting is the large title; "Home" folds into the bar once it scrolls away.
                ToolbarItem(placement: .principal) {
                    Text("Home")
                        .cw(.headline)
                        .foregroundStyle(Color.ink)
                        .opacity(scrolled ? 1 : 0)
                        .animation(.cwOut(CW.d2), value: scrolled)
                        .accessibilityHidden(!scrolled)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showNotifications = true } label: {
                        Image(systemName: "bell")
                            .overlay(alignment: .topTrailing) {
                                if viewModel.hasNewActivities {
                                    Circle().fill(Color.ink).frame(width: 7, height: 7).offset(x: 2, y: -1)
                                }
                            }
                    }
                    .accessibilityLabel(viewModel.hasNewActivities ? "Updates, new" : "Updates")
                    Button { showWrite = true } label: { Image(systemName: "square.and.pencil") }
                        .accessibilityLabel("Write")
                }
            }
            .tint(Color.ink)
            .navigationDestination(for: String.self) { BookDetailView(bookId: $0, user: user).bookZoomDestination($0) }
            .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
            .navigationDestination(for: ListNav.self) { ListDetailView(nav: $0, viewer: user) }
            .navigationDestination(for: ShelfNav.self) { RailGridView(shelf: $0) }
            .sheet(isPresented: $showNotifications) {
                NotificationsView(
                    activities: viewModel.friendsActivities,
                    user: user,
                    followRequests: viewModel.followRequests,
                    onRespondToRequest: { viewModel.respondToFollowRequest($0, accept: $1) }
                )
                .onAppear { viewModel.markActivitiesViewed() }
            }
            .sheet(item: $previewActivity, onDismiss: {
                if let name = chatAfterPreview {
                    chatAfterPreview = nil
                    chatUsername = name
                    showChat = true
                }
            }) { activity in
                FriendActivityPopup(
                    activity: activity,
                    onOpenBook: { id in
                        previewActivity = nil
                        path.append(id)
                    },
                    onMessage: {
                        chatAfterPreview = activity.username
                        previewActivity = nil
                    }
                )
            }
            .fullScreenCover(isPresented: $showWrite) { WriteView(username: user.username ?? "") }
            .fullScreenCover(isPresented: $showChat) { MessagesStack(root: .chat(username: chatUsername), viewer: user) }
        }
    }

    // MARK: - Greeting

    /// The server's greeting (time of day in the reader's zone) once it lands;
    /// the device clock says the same thing until then, so the line never jumps.
    private var greeting: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let local = hour < 12 ? "Good morning" : (hour < 17 ? "Good afternoon" : "Good evening")
        // An empty server greeting falls back too (it printed ", name").
        let hello = viewModel.greeting.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.flatMap { $0.isEmpty ? nil : $0 } ?? local
        return Text("\(hello), \(user.username ?? "reader")")
            .cw(.largeTitle)
            .foregroundStyle(Color.ink)
            .lineLimit(2)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 2)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Feed

    @ViewBuilder
    private var feed: some View {
        if viewModel.errorMessage != nil {
            CalmState(.error(retry: { Task { await viewModel.load() } }))
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 16)
        }

        if let stats = viewModel.stats {
            HStack(spacing: 8) {
                if stats.currentStreak > 0 { StreakChip(days: stats.currentStreak) }
                LevelChip(level: stats.level, progress: ReaderProgress(entry: stats).ringFill)
            }
            .padding(.horizontal, CW.gutter)
        }

        if let book = viewModel.lastLoggedBook {
            // The whole card opens the Book, where the page log lives.
            NavigationLink(value: book.bookID) { ReadingNowCard(book: book) }
                .buttonStyle(.plain)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 16)
        } else if viewModel.shelfSize == 0 {
            newReader
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
        }

        VStack(alignment: .leading, spacing: 28) {
            if !viewModel.friendsActivities.isEmpty {
                friendsRail(eyebrow: "Your people", title: "Between covers.", activities: viewModel.friendsActivities)
            } else if viewModel.showsCommunityRail {
                friendsRail(eyebrow: "Around Paperboxd", title: "What readers are into.", activities: viewModel.communityActivities)
            }

            if !viewModel.nowCards.isEmpty { rightNow }

            let modules = viewModel.visibleModules
            if let first = modules.first {
                forYou(title: first.title, items: first.books)
            } else if !viewModel.pickedForYou.isEmpty {
                forYou(title: "Picked from what you read.", items: viewModel.pickedForYou)
            }

            ForEach(modules.dropFirst()) { module in
                rail(eyebrow: Self.eyebrow(for: module.kind), title: module.title, items: module.books)
            }
            if !modules.isEmpty && !viewModel.pickedForYou.isEmpty {
                rail(eyebrow: "For you", title: "Picked from what you read.", items: viewModel.pickedForYou)
            }
            if !viewModel.trending.isEmpty {
                rail(eyebrow: "This week", title: "Trending on Paperboxd.", items: viewModel.trending)
            }
            if !viewModel.rising.isEmpty {
                rail(eyebrow: "Rising", title: "Picking up speed.", items: viewModel.rising)
            }
            if !viewModel.mostTBR.isEmpty {
                rail(eyebrow: "Most saved", title: "Going onto TBRs.", items: viewModel.mostTBR)
            }
            if !viewModel.freshShelves.isEmpty {
                rail(eyebrow: "Just added", title: "New on the shelves.", items: viewModel.freshShelves)
            }
        }
        .padding(.top, 28)
    }

    /// Short caps label per module kind; the title itself is the server's.
    private static func eyebrow(for kind: String) -> String {
        switch kind {
        case "continue_reading":            return "Right now"
        case "next_read":                   return "Next"
        case "picked_for_you", "ready_for": return "For you"
        case "because_you_loved":           return "Because"
        case "your_people":                 return "Your friends"
        case "people_like_you", "taste_twin", "trending_like_you": return "Readers like you"
        case "from_your_tbr":               return "Your pile"
        case "hidden_gem":                  return "Hidden gem"
        case "wild_card":                   return "Wild card"
        default:                            return "For you"
        }
    }

    // MARK: - New reader

    private var newReader: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                        .strokeBorder(Color.line2, lineWidth: 1.5)
                        .frame(width: 52, height: 78)
                        .overlay(Image(systemName: "plus").foregroundStyle(Color.muted))
                }
            }
            .accessibilityHidden(true)
            Text("Your shelves are empty.").cw(.title3).foregroundStyle(Color.ink)
            Text("Add a few books and Home fills up with friends, shelves and picks.")
                .cw(.callout).foregroundStyle(Color.muted)
            HStack(spacing: 8) {
                Button("Find a book") { selectTab(.search) }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                Button { openJazy("") } label: {
                    HStack(spacing: 6) {
                        PipFace().pipSized(20)
                        Text("Ask Jazy")
                    }
                }
                .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }

    // MARK: - Between covers

    private func friendsRail(eyebrow: String, title: String, activities: [FriendActivity]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(eyebrow: eyebrow, title: title).padding(.horizontal, CW.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(activities.prefix(10)) { a in
                        Button { previewActivity = a } label: { FriendTile(activity: a) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Right now

    private var rightNow: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(eyebrow: "Right now on Paperboxd", title: "What's happening.")
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 8)
            ForEach(viewModel.nowCards) { card in
                if let book = card.book {
                    NavigationLink(value: book.id) { nowRow(card) }.buttonStyle(.plain)
                } else if let listID = card.listID, let username = card.username {
                    NavigationLink(value: ListNav(listId: listID, username: username)) { nowRow(card) }.buttonStyle(.plain)
                } else {
                    nowRow(card)
                }
            }
        }
    }

    private func nowRow(_ card: NowCard) -> some View {
        HStack(alignment: .top, spacing: 14) {
            if let book = card.book {
                BookCoverView(url: book.coverURL, width: CW.coverS, cornerRadius: 3, title: book.title)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(card.headline).cw(.callout).foregroundStyle(Color.ink)
                if let excerpt = card.excerpt {
                    Text("“\(excerpt)”").cw(.footnote).foregroundStyle(Color.muted).lineLimit(3)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    // MARK: - For you + rails

    /// The board's 03: a two-up grid with the server's "why" under each cover.
    private func forYou(title: String, items: [RecommendationItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(eyebrow: "For you", title: title) {
                if items.count > 4 { SeeAllButton { path.append(ShelfNav(title: title, items: items)) } }
            }
            .padding(.horizontal, CW.gutter)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                      alignment: .leading, spacing: 18) {
                ForEach(items.prefix(4)) { item in
                    NavigationLink(value: item.id) {
                        VStack(alignment: .leading, spacing: 8) {
                            GridCoverCell(url: item.coverURL, title: item.title, author: item.authorLine)
                                .bookZoomSource(item.id)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.geist(13, .semibold, relativeTo: .footnote)).foregroundStyle(Color.ink)
                                if let why = item.reason, !why.isEmpty {
                                    Text(why).font(.geist(12, relativeTo: .caption)).foregroundStyle(Color.muted)
                                }
                            }
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .verdictMenu(item, viewModel)
                }
            }
            .padding(.horizontal, CW.gutter)
        }
    }

    private func rail(eyebrow: String, title: String, items: [RecommendationItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(eyebrow: eyebrow, title: title) {
                SeeAllButton { path.append(ShelfNav(title: title, items: items)) }
            }
            .padding(.horizontal, CW.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: CW.shelfGap) {
                    ForEach(items) { item in
                        NavigationLink(value: item.id) {
                            BookCoverView(url: item.coverURL, width: 88, cornerRadius: 3, title: item.title, author: item.authorLine)
                                .bookZoomSource(item.id)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.title)
                        .verdictMenu(item, viewModel)
                    }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }
}

// MARK: - Verdicts

private extension View {
    /// Hold a cover: the system lifts it and offers the five verdicts. Every
    /// verdict but Love it takes the book off every rail with a short fade.
    func verdictMenu(_ item: RecommendationItem, _ vm: HomeViewModel) -> some View {
        contextMenu {
            ForEach(HomeViewModel.Verdict.allCases, id: \.self) { v in
                Button { withAnimation(.cwOut(CW.d2)) { vm.giveVerdict(v, on: item) } } label: {
                    Label(v.label, systemImage: v.symbol)
                }
            }
        } preview: {
            BookCoverView(url: item.coverURL, width: 150, cornerRadius: 3, title: item.title, author: item.authorLine)
        }
    }
}

// MARK: - Reading now

/// The book you're on, on its own cover's colour. Text is ink or paper,
/// whichever reads on that colour; pages in mono.
private struct ReadingNowCard: View {
    let book: LastLoggedBook
    @State private var tint: CoverTint

    init(book: LastLoggedBook) {
        self.book = book
        _tint = State(initialValue: .fallback(title: book.title))
    }

    var body: some View {
        let fg = tint.text
        HStack(spacing: 14) {
            BookCoverView(url: book.coverURL, width: CW.coverS, cornerRadius: 3, title: book.title, author: book.author)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(book.title).font(.geist(15, .semibold, relativeTo: .subheadline)).lineLimit(2)
                    Spacer(minLength: 0)
                    Text("Reading now").cw(.label).opacity(0.72).fixedSize()
                }
                if book.totalPages > 0 {
                    Capsule().fill(fg.opacity(0.18)).frame(height: 6)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule().fill(fg).frame(width: geo.size.width * CGFloat(book.displayPercent) / 100)
                            }
                        }
                }
                HStack {
                    Text(book.totalPages > 0 ? "p. \(book.currentPage) of \(book.totalPages)" : "p. \(book.currentPage)")
                        .font(.geistMono(13, relativeTo: .footnote))
                        .monospacedDigit()
                    Spacer(minLength: 8)
                    Text("Log pages")
                        .font(.geist(14, .semibold, relativeTo: .subheadline))
                        .foregroundStyle(tint.color)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(fg, in: Capsule())
                }
            }
        }
        .foregroundStyle(fg)
        .padding(14)
        .background(tint.color, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
        .animation(.cwOut(CW.d3), value: tint)
        .task(id: book.bookID) { tint = await CoverTint.load(url: book.coverURL, title: book.title) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reading now: \(book.title), page \(book.currentPage)\(book.totalPages > 0 ? " of \(book.totalPages)" : "")")
        .accessibilityHint("Opens the book to log pages")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Friend tile

/// Between covers: the book with the friend's avatar tucked on its corner.
private struct FriendTile: View {
    let activity: FriendActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                BookCoverView(url: activity.bookCover, width: 78, cornerRadius: 3, title: activity.objectTitle ?? "")
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
                    .frame(maxHeight: .infinity, alignment: .top)
                // ponytail: the following feed sends no cover, so friend books are typeset by title;
                // fetch Endpoints.book per tile if that reads wrong.
                AvatarView(url: activity.avatarURL, size: 40, name: activity.name.isEmpty ? activity.username : activity.name)
                    .background(Circle().fill(Color.paper).padding(-3))
            }
            .frame(width: 96, height: 118)
            VStack(alignment: .leading, spacing: 0) {
                Text(activity.displayName).font(.geist(13, .semibold, relativeTo: .footnote)).foregroundStyle(Color.ink)
                Text(activity.verbPhrase).font(.geist(12, relativeTo: .caption)).foregroundStyle(Color.muted)
            }
            .lineLimit(1)
        }
        .frame(width: 96, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(activity.displayName) \(activity.verbPhrase) \(activity.objectTitle ?? "")")
    }
}

// MARK: - Loading

/// Known shape, so a skeleton: chips, the card and two rails sheen at 1.4 s.
private struct HomeSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                block(64, 32, Capsule())
                block(96, 32, Capsule())
            }
            .padding(.horizontal, CW.gutter)
            block(nil, 104, RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
                .padding(.horizontal, CW.gutter)
                .padding(.top, 16)
            ForEach([(140.0, 200.0), (100.0, 220.0)], id: \.0) { w in
                VStack(alignment: .leading, spacing: 8) {
                    block(w.0, 11, Capsule())
                    block(w.1, 20, Capsule())
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 28)
                .padding(.bottom, 14)
                HStack(spacing: CW.shelfGap) {
                    ForEach(0..<4, id: \.self) { _ in block(88, 132, RoundedRectangle(cornerRadius: CW.coverRadius)) }
                }
                .padding(.horizontal, CW.gutter)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private func block(_ w: CGFloat?, _ h: CGFloat, _ shape: some Shape) -> some View {
        shape.fill(Color.surface2)
            .frame(width: w, height: h)
            .frame(maxWidth: w == nil ? .infinity : nil)
            .pbShimmer()
            .clipShape(shape)
    }
}

// MARK: - See all

/// A rail opened as a grid.
struct ShelfNav: Hashable {
    let title: String
    let items: [RecommendationItem]
}

private struct RailGridView: View {
    let shelf: ShelfNav

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 16) {
                ForEach(shelf.items) { item in
                    NavigationLink(value: item.id) {
                        GridCoverCell(url: item.coverURL, title: item.title, author: item.authorLine)
                            .bookZoomSource(item.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 12)
        }
        .background(Color.paper)
        .navigationTitle(shelf.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
