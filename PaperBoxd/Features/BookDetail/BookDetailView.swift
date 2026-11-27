import SwiftUI

/// AppBook: a band in the cover's own colour at the top, paper below, one row
/// of five actions, and the sections the web Book has. Every action opens a
/// native sheet or alert over the page.
struct BookDetailView: View {
    let bookId: String
    let user: User
    /// Set when Ask Jazy opened this page: keeps the why ("From Ask Jazy · 94 match").
    var jazyMatch: (percent: Int, ask: String)?

    @StateObject private var viewModel: BookDetailViewModel
    @Environment(\.openURL) private var openURL
    @State private var coverTint: CoverTint?
    @State private var scrolled = false
    @State private var descriptionExpanded = false
    @State private var showAllReviews = false
    @State private var sheet: BookSheet?
    @State private var showWrite = false
    @State private var showReader = false
    @State private var showRateGate = false
    @State private var reportReviewTarget: BookReview?
    @State private var shelvedTick = 0

    private enum BookSheet: String, Identifiable { case shelve, rate, review, pages, share, addToList; var id: String { rawValue } }

    init(bookId: String, user: User, jazyMatch: (percent: Int, ask: String)? = nil) {
        self.bookId = bookId
        self.user = user
        self.jazyMatch = jazyMatch
        _viewModel = StateObject(wrappedValue: BookDetailViewModel(bookId: bookId, user: user))
    }

    #if DEBUG
    init(preview viewModel: BookDetailViewModel) {
        self.bookId = viewModel.bookId
        self.user = viewModel.user
        _viewModel = StateObject(wrappedValue: viewModel)
    }
    #endif

    // MARK: - Derived state

    private var state: UserBookState { viewModel.bookState }
    private var currentPage: Int { viewModel.progress?.currentPage ?? 0 }
    private var isFinished: Bool { state.isRead }
    /// The server files a part-read book as to-read, so pages count as reading.
    private var isReading: Bool { !isFinished && (state.isOnShelf || currentPage > 0) }
    private var rated: Bool { (viewModel.myReview?.rating ?? 0) > 0 }
    private var reviewed: Bool { !(viewModel.myReview?.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var shelfLabel: String {
        if isFinished { return "Finished" }
        if isReading { return "Reading" }
        if state.isTBR { return "TBR" }
        return "Shelve"
    }

    /// The band's status pill: "Reading · p. 212", "Finished · 21 Nov".
    private var statusLine: String? {
        if isFinished { return BookDates.short(viewModel.progress?.finishedAt).map { "Finished · \($0)" } ?? "Finished" }
        if isReading { return currentPage > 0 ? "Reading · p. \(currentPage)" : "Reading" }
        if state.isTBR { return "Want to read" }
        return nil
    }

    /// The share card's status, mirroring the shelf; nil hides the badge.
    private var shareStatus: ShareStatus? {
        if isFinished { return .finished }
        if isReading { return .reading }
        if state.isTBR { return .want }
        if state.isLiked { return .favourite }
        return nil
    }

    private var bandColor: Color { coverTint?.color ?? Color.surface2 }
    private var bandText: Color { coverTint?.text ?? Color.ink }
    private var bandIsDark: Bool { coverTint?.tone == .paper }

    // MARK: - Body

    var body: some View {
        Group {
            if let book = viewModel.book {
                page(book)
            } else if viewModel.isLoading {
                skeleton
            } else {
                CalmState(.error(message: viewModel.errorMessage ?? "Shelf jammed — try again") {
                    Task { await viewModel.retry() }
                })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(scrolled ? (viewModel.book?.title ?? "") : "")
        .navigationBarTitleDisplayMode(.inline)
        // The bar takes the band's colour until the title scrolls under it, so
        // the band runs to the top edge; then it's paper with the title.
        .toolbarBackground(scrolled ? Color.paper : bandColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(!scrolled && bandIsDark ? .dark : .light, for: .navigationBar)
        .toolbar { toolbarItems }
        .hidesBottomDock()
        .cwToast($viewModel.toastMessage)
        .sensoryFeedback(.success, trigger: shelvedTick)
        .task(id: viewModel.book?.id) {
            guard let book = viewModel.book else { return }
            let loaded = await CoverTint.load(url: book.coverURL, title: book.title)
            withAnimation(.cwInOut(0.6)) { coverTint = loaded }
        }
        .confirmationDialog("Report review", isPresented: Binding(
            get: { reportReviewTarget != nil },
            set: { if !$0 { reportReviewTarget = nil } }
        ), titleVisibility: .visible) {
            ForEach(ModerationService.reportReasons, id: \.self) { reason in
                Button(reason) {
                    guard let target = reportReviewTarget else { return }
                    Task {
                        try? await ModerationService.report(contentType: "review",
                                                            contentID: "book:\(bookId):user:\(target.userID)",
                                                            reason: reason)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Log a few pages first", isPresented: $showRateGate) {
            Button("Got it", role: .cancel) {}
        } message: {
            Text("Rating and reviewing open up once you're \(BookDetailViewModel.minPagesToRate) pages in — or once you've marked the book as finished.")
        }
        .sheet(item: $sheet) { which in
            if let book = viewModel.book { sheetContent(which, book) }
        }
        .sheet(isPresented: $viewModel.showFinishSheet) {
            FinishSheet(viewModel: viewModel)
        }
        .fullScreenCover(isPresented: $showWrite) {
            if let book = viewModel.book {
                WriteView(username: user.username ?? "", preselectedBook: book)
            }
        }
        .fullScreenCover(isPresented: $showReader) {
            if let book = viewModel.book, let raw = book.readLinks?.gutenbergHtmlUrl, let url = URL(string: raw) {
                GutenbergReaderView(title: book.title, url: url)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if let book = viewModel.book {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { sheet = .share } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Share")
                Menu {
                    Button { showWrite = true } label: { Label("Write a thought", systemImage: "square.and.pencil") }
                    if let link = URL(string: "https://paperboxd.in/b/\(book.slug ?? book.id)") {
                        Button {
                            UIPasteboard.general.url = link
                            viewModel.toastMessage = "Link copied"
                        } label: { Label("Copy link", systemImage: "link") }
                    }
                    if viewModel.currentShelf != nil {
                        Button(role: .destructive) { shelve(nil) } label: {
                            Label("Remove from library", systemImage: "minus.circle")
                        }
                    }
                } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("More")
            }
        }
    }

    // MARK: - Page

    private func page(_ book: Book) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                band(book)
                actionRow
                if let jazyMatch { fromJazy(jazyMatch).padding(.horizontal, CW.gutter).padding(.top, 16) }
                if isFinished {
                    mineCard
                    similarRail(eyebrow: "From readers who loved this", title: "Readers like you also loved", width: 88)
                } else if isReading {
                    PageProgressView(
                        progress: viewModel.progress,
                        bookPageCount: book.pageCount,
                        onUpdate: { cp, tp in await viewModel.updateProgress(currentPage: cp, totalPages: tp) },
                        onOpenLog: { sheet = .pages }
                    )
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 16)
                }
                proof
                ratings
                about(book)
                ReadNowSection(book: book, onReadFree: { showReader = true })
                liveLine
                friendsSay
                allReviews
                if !isFinished {
                    similarRail(eyebrow: "Readers also enjoyed", title: "If this stayed with you", width: CW.coverM)
                }
                details(book)
            }
            .padding(.bottom, 48)
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > 300
        } action: { _, past in
            withAnimation(.cwOut(CW.d2)) { scrolled = past }
        }
    }

    // MARK: - Band

    private func band(_ book: Book) -> some View {
        VStack(spacing: 0) {
            BookCoverView(url: book.coverURL, width: 132, cornerRadius: 0, title: book.title, author: book.authorLine, lifted: true)
                .accessibilityHidden(true)

            Text(book.title)
                .font(.geist(24, .semibold, relativeTo: .title2))
                .tracking(-0.72)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
                .accessibilityAddTraits(.isHeader)

            if !book.authors.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(book.authors.enumerated()), id: \.offset) { idx, author in
                        NavigationLink(value: AuthorNav(name: author)) {
                            Text(author + (idx == book.authors.count - 1 ? " →" : ","))
                                .font(.geist(15, relativeTo: .callout))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .opacity(0.86)
                .padding(.top, 4)
            }

            if let meta = metaLine(book) {
                Text(meta)
                    .font(.geistMono(11, .medium, relativeTo: .caption2))
                    .tracking(1.32)
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .opacity(0.74)
                    .padding(.top, 10)
            }

            if let r = ratingLine(book) {
                HStack(spacing: 8) {
                    StarRow(rating: r.value, size: 13, on: bandText, off: bandText.opacity(0.25))
                    Text(r.line).font(.geistMono(13, relativeTo: .footnote)).monospacedDigit().opacity(0.86)
                }
                .padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(format: "Rated %.1f. ", r.value) + r.line)
            }

            if let statusLine {
                Text(statusLine)
                    .font(.geistMono(11, .semibold, relativeTo: .caption2))
                    .tracking(0.88)
                    .textCase(.uppercase)
                    .foregroundStyle(Color(rgb: 0xF6F6F4))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 28)
                    .background(Color(rgb: 0x111110).opacity(0.88), in: Capsule())
                    .padding(.top, 12)
            }
        }
        .foregroundStyle(bandText)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 8)
        .padding(.bottom, 22)
        // Runs up under the bar and into the pull-down overscroll.
        .background(bandColor.padding(.top, -600))
    }

    private func metaLine(_ book: Book) -> String? {
        let parts = [book.publishedYear, book.pageCount.map { "\($0) pages" }, book.categories.first].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Paperboxd's own average once readers have rated it; the publisher's,
    /// labelled as such, until then.
    private func ratingLine(_ book: Book) -> (value: Double, line: String)? {
        if let r = viewModel.readerStats?.rating, let n = viewModel.readerStats?.ratingsCount, n > 0 {
            return (r, String(format: "%.1f · ", r) + "\(n.formatted()) rating\(n == 1 ? "" : "s")")
        }
        if let r = book.averageRating { return (r, String(format: "%.1f · publisher", r)) }
        return nil
    }

    // MARK: - Actions

    private var actionRow: some View {
        HStack(alignment: .top, spacing: 4) {
            action(shelfLabel, icon: viewModel.currentShelf == nil ? "plus" : "checkmark", on: viewModel.currentShelf != nil) {
                sheet = .shelve
            }
            action(state.isLiked ? "Liked" : "Like", icon: state.isLiked ? "heart.fill" : "heart", on: state.isLiked) {
                Task { await viewModel.toggleLike() }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: state.isLiked) { _, liked in liked }
            action(rated ? "Rated" : "Rate", icon: rated ? "star.fill" : "star", on: rated) { gated(.rate) }
            action("Review", icon: "square.and.pencil", on: reviewed) { gated(.review) }
            if isFinished {
                action("Share", icon: "square.and.arrow.up", on: false) { sheet = .share }
            } else {
                action("Progress", icon: "chart.bar", on: false) { sheet = .pages }
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private func action(_ label: String, icon: String, on: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(on ? Color.onInk : Color.ink)
                    .frame(width: 48, height: 48)
                    .background(on ? Color.ink : Color.surface2, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
                Text(label)
                    .font(.geist(12, .medium, relativeTo: .caption))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .animation(.cwOut(CW.d2), value: on)
    }

    /// Rate and Review wait for 20 pages (or a finish); a gated tap explains why.
    private func gated(_ which: BookSheet) {
        guard viewModel.canRate else { showRateGate = true; return }
        sheet = which
    }

    private func shelve(_ target: BookDetailViewModel.LibraryShelf?) {
        sheet = nil
        if target != nil { shelvedTick += 1 }
        Task { await viewModel.selectShelf(target) }
    }

    @ViewBuilder
    private func sheetContent(_ which: BookSheet, _ book: Book) -> some View {
        switch which {
        case .shelve:
            ShelveSheet(current: viewModel.currentShelf, onSelect: shelve,
                        onAddToList: user.username.map { _ in { sheet = .addToList } })
        case .rate:
            RateSheet(initial: viewModel.myReview?.rating ?? 0,
                      isSubmitting: viewModel.isSubmittingReview,
                      canDelete: rated || reviewed,
                      onSave: { rating in
                          Task { if await viewModel.submitReview(rating: rating, review: viewModel.myReview?.review) { sheet = nil } }
                      },
                      onDelete: removeReview)
        case .review:
            ReviewSheet(initial: viewModel.myReview?.review ?? "",
                        isSubmitting: viewModel.isSubmittingReview,
                        canDelete: rated || reviewed,
                        onPost: { text in
                            Task { if await viewModel.submitReview(rating: viewModel.myReview?.rating ?? 0, review: text) { sheet = nil } }
                        },
                        onDelete: removeReview)
        case .pages:
            LogPagesSheet(page: currentPage,
                          total: viewModel.progress?.totalPages ?? book.pageCount ?? 0,
                          finishLine: PageProgressView.finishLine(viewModel.progress?.estimatedFinishDate),
                          onSave: { cp, tp in Task { await viewModel.updateProgress(currentPage: cp, totalPages: tp) } })
        case .share:
            BookShareSheet(book: book, user: user, status: shareStatus, userRating: viewModel.myReview?.rating)
        case .addToList:
            AddToListSheet(book: book, username: user.username ?? "")
        }
    }

    private func removeReview() {
        Task { if await viewModel.deleteReview() { sheet = nil } }
    }

    // MARK: - Sections

    /// AppJazyMatch 06: a quiet line under the actions with the ask that found it.
    private func fromJazy(_ origin: (percent: Int, ask: String)) -> some View {
        HStack(spacing: 12) {
            PipGlyph(blink: false, gaze: 0, excited: false, thinking: false)
                .pipSized(22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("From Ask Jazy · \(origin.percent) match").cw(.label).foregroundStyle(Color.muted)
                Text("“\(origin.ask)”")
                    .font(.geist(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .bookCard(radius: 14)
        .accessibilityElement(children: .combine)
    }

    /// Finished: your stars and your thought lead.
    @ViewBuilder
    private var mineCard: some View {
        if let mine = viewModel.myReview, rated || reviewed {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Your rating").cw(.label).foregroundStyle(Color.muted)
                    Spacer()
                    if let date = BookDates.short(mine.reviewedAt) { Text(date).cw(.label).foregroundStyle(Color.muted) }
                }
                if let r = mine.rating, r > 0 {
                    StarRow(rating: Double(r), size: 18, on: Color.ink, off: Color.surface3)
                        .accessibilityLabel("\(r) of 5 stars")
                }
                if reviewed, let text = mine.review {
                    Text(text).cw(.callout).foregroundStyle(Color.ink2)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bookCard()
            .padding(.horizontal, CW.gutter)
            .padding(.top, 16)
        }
    }

    @ViewBuilder
    private var proof: some View {
        let friends = viewModel.friendsOnBook
        if !friends.isEmpty {
            HStack(spacing: 12) {
                HStack(spacing: -8) {
                    ForEach(friends.prefix(3)) { friend in
                        AvatarView(url: friend.avatarURL?.replacingOccurrences(of: "http://", with: "https://"),
                                   size: 28, name: friend.displayName)
                            .overlay(Circle().strokeBorder(Color.surface, lineWidth: 2))
                    }
                }
                Text("\(Text(friendNames).fontWeight(.semibold))\(friendVerb)")
                    .font(.geist(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .bookCard(radius: 16)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
            .accessibilityElement(children: .combine)
        }
    }

    /// "Omar, Sana and 3 others", from the friends the API sends.
    private var friendNames: String {
        let names = viewModel.friendsOnBook.map(\.displayName)
        switch names.count {
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default:
            let rest = names.count - 2
            return "\(names[0]), \(names[1]) and \(rest) other\(rest == 1 ? "" : "s")"
        }
    }

    private var friendVerb: String {
        let one = viewModel.friendsOnBook.count == 1
        if viewModel.friendsReadingCount > 0 { return one ? " is reading this" : " are reading this" }
        return one ? " has this on a shelf" : " have this on a shelf"
    }

    @ViewBuilder
    private var ratings: some View {
        if let avg = viewModel.readerStats?.rating {
            section("Ratings on Paperboxd") {
                HStack(alignment: .center, spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(format: "%.1f", avg))
                            .font(.geistMono(34, .semibold, relativeTo: .largeTitle))
                            .tracking(-1.36)
                        Text("/ 5").cw(.footnote).foregroundStyle(Color.muted)
                    }
                    if let shares = viewModel.ratingShares {
                        VStack(spacing: 5) {
                            ForEach(Array(shares.enumerated()), id: \.offset) { i, share in
                                histogramRow(star: 5 - i, share: share)
                            }
                        }
                    } else if let n = viewModel.readerStats?.ratingsCount {
                        Text("\(n.formatted()) rating\(n == 1 ? "" : "s")").cw(.footnote).foregroundStyle(Color.muted)
                        Spacer(minLength: 0)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func histogramRow(star: Int, share: Double) -> some View {
        HStack(spacing: 10) {
            Text("\(star)").frame(width: 18, alignment: .leading)
            Capsule().fill(Color.surface3)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { g in Capsule().fill(Color.ink).frame(width: g.size.width * share) }
                }
            Text("\(Int((share * 100).rounded()))%").frame(width: 34, alignment: .trailing)
        }
        .font(.geistMono(12, .medium, relativeTo: .caption))
        .foregroundStyle(Color.muted)
    }

    @ViewBuilder
    private func about(_ book: Book) -> some View {
        if let desc = book.description {
            section("About this book") {
                Text(desc)
                    .font(.geist(15, relativeTo: .callout))
                    .lineSpacing(5)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(descriptionExpanded ? nil : 4)
                if desc.count > 220 {
                    Button(descriptionExpanded ? "Show less" : "Read more") {
                        withAnimation(.cwOut(CW.d2)) { descriptionExpanded.toggle() }
                    }
                    .font(.geist(14, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                    .underline()
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                }
            }
        }
    }

    @ViewBuilder
    private var liveLine: some View {
        if let s = viewModel.readerStats, s.reading > 0 || s.tbr > 0 {
            let parts = [s.reading > 0 ? "\(s.reading.formatted()) reading now" : nil,
                         s.tbr > 0 ? "\(s.tbr.formatted()) want to read" : nil].compactMap { $0 }
            HStack(spacing: 12) {
                if s.reading > 0 { LiveDot() }
                Text(parts.joined(separator: " · "))
                    .font(.geistMono(13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .bookCard(radius: 16)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
        }
    }

    private var friendsSay: some View {
        section("What friends say") {
            if viewModel.friendReviews.isEmpty {
                Text("No reviews from people you follow yet.").cw(.footnote).foregroundStyle(Color.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.friendReviews.prefix(5).enumerated()), id: \.element.id) { idx, r in
                        ReviewRow(name: r.displayName, avatarURL: r.avatarURL, rating: r.rating, text: r.review,
                                  date: r.reviewedAt, divider: idx > 0)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var allReviews: some View {
        let all = viewModel.reviews.filter { !($0.review ?? "").isEmpty || ($0.rating ?? 0) > 0 }
        if !all.isEmpty {
            section("All reviews") {
                VStack(spacing: 0) {
                    ForEach(Array((showAllReviews ? all : Array(all.prefix(3))).enumerated()), id: \.element.id) { idx, r in
                        ReviewRow(name: r.username, avatarURL: r.avatarURL, rating: r.rating, text: r.review,
                                  date: r.reviewedAt, divider: idx > 0, onReport: { reportReviewTarget = r })
                    }
                }
                if all.count > 3 {
                    Button(showAllReviews ? "Fewer reviews" : "All reviews · \(all.count)") {
                        withAnimation(.cwOut(CW.d3)) { showAllReviews.toggle() }
                    }
                    .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                }
            }
        }
    }

    @ViewBuilder
    private func similarRail(eyebrow: String, title: String, width: CGFloat) -> some View {
        if !viewModel.similarBooks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(eyebrow: eyebrow, title: title).padding(.horizontal, CW.gutter)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: CW.shelfGap) {
                        ForEach(viewModel.similarBooks) { item in
                            NavigationLink(value: item.id) {
                                BookCoverView(url: item.coverURL, width: width, cornerRadius: 0, title: item.title)
                                    .bookZoomSource(item.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.title)
                        }
                    }
                    .padding(.horizontal, CW.gutter)
                    .padding(.vertical, 12)
                }
            }
            .padding(.top, 24)
        }
    }

    private func details(_ book: Book) -> some View {
        let rows: [(String, String)] = [
            book.volumeInfo.publisher.map { ("Publisher", $0) },
            BookDates.published(book.volumeInfo.publishedDate).map { ("Published", $0) },
            book.pageCount.map { ("Pages", "\($0)") },
            readingTime(book).map { ("Time to read", $0) },
        ].compactMap { $0 }
        return Group {
            if !rows.isEmpty {
                section("Details") {
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(rows.indices, id: \.self) { i in
                            GridRow {
                                Text(rows[i].0).foregroundStyle(Color.muted).frame(width: 110, alignment: .leading)
                                Text(rows[i].1).foregroundStyle(Color.ink).monospacedDigit()
                            }
                        }
                    }
                    .font(.geist(14, relativeTo: .subheadline))
                }
            }
        }
    }

    private func readingTime(_ book: Book) -> String? {
        guard let pages = book.pageCount else { return nil }
        let minutes = Int((Double(pages) / 40 * 60).rounded())
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    /// `bp-sec`: a mono label over its content, 20 down from the last block.
    private func section<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(label).cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 20)
    }

    // MARK: - Skeleton (05)

    private var skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 10) {
                    bone(132, 198, radius: CW.coverRadius)
                    bone(200, 22).padding(.top, 8)
                    bone(120, 14)
                    bone(170, 12)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 22)
                .background(Color.surface2.padding(.top, -600))

                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { _ in
                        Circle().fill(Color.surface2).frame(width: 48, height: 48).pbShimmer().clipShape(Circle())
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }

                VStack(alignment: .leading, spacing: 12) {
                    bone(90, 11, on: Color.surface2)
                    RoundedRectangle(cornerRadius: CW.innerRadius).fill(Color.surface2).frame(height: 64).pbShimmer()
                        .clipShape(RoundedRectangle(cornerRadius: CW.innerRadius))
                    bone(nil, 13, on: Color.surface2)
                    bone(260, 13, on: Color.surface2)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 20)
            }
        }
        .scrollDisabled(true)
        .accessibilityLabel("Loading book")
    }

    private func bone(_ w: CGFloat?, _ h: CGFloat, radius: CGFloat = 4, on fill: Color = Color.surface3) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(fill)
            .frame(width: w, height: h)
            .frame(maxWidth: w == nil ? .infinity : nil)
            .pbShimmer()
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

extension BookDetailViewModel.LibraryShelf: Hashable {}

// MARK: - Pieces

extension View {
    /// The Book page's paper cards (`bp-prog`, `bp-mine`, `bp-proof`): surface + hairline.
    func bookCard(radius: CGFloat = 20) -> some View {
        background(Color.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
    }
}

/// Five stars, filled to the nearest half.
struct StarRow: View {
    let rating: Double
    var size: CGFloat = 14
    var on: Color = .ink
    var off: Color = .surface3

    var body: some View {
        HStack(spacing: size * 0.15) {
            ForEach(1...5, id: \.self) { i in
                let v = rating - Double(i - 1)
                Image(systemName: v >= 0.75 ? "star.fill" : (v >= 0.25 ? "star.leadinghalf.filled" : "star.fill"))
                    .font(.system(size: size))
                    .foregroundStyle(v >= 0.25 ? on : off)
            }
        }
        .accessibilityHidden(true)
    }
}

/// `bp-rev`: avatar, name, stars, date, the words; a flag for others' reviews.
private struct ReviewRow: View {
    let name: String
    let avatarURL: String?
    let rating: Int?
    let text: String?
    let date: String?
    var divider = false
    var onReport: (() -> Void)? = nil
    @State private var expanded = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(url: avatarURL?.replacingOccurrences(of: "http://", with: "https://"), size: 36, name: name)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(name).font(.geist(13, .semibold, relativeTo: .footnote)).foregroundStyle(Color.ink).lineLimit(1)
                    if let rating, rating > 0 {
                        StarRow(rating: Double(rating), size: 11)
                    }
                    if let d = BookDates.short(date) { Text(d).cw(.footnote).foregroundStyle(Color.muted) }
                    Spacer(minLength: 0)
                    if let onReport {
                        Button(action: onReport) {
                            Image(systemName: "flag").font(.system(size: 12)).foregroundStyle(Color.muted)
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Report review")
                    }
                }
                if let text, !text.isEmpty {
                    Text(text)
                        .font(.geist(14, relativeTo: .subheadline))
                        .lineSpacing(6)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(expanded ? nil : 4)
                        .onTapGesture { withAnimation(.cwOut(CW.d2)) { expanded.toggle() } }
                }
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { if divider { Rectangle().fill(Color.line).frame(height: 1) } }
        .accessibilityElement(children: .combine)
        .accessibilityValue(rating.map { "\($0) of 5 stars" } ?? "")
    }
}

/// Server dates as the boards print them.
enum BookDates {
    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        return day.date(from: String(s.prefix(10)))
    }

    /// "21 Nov".
    static func short(_ s: String?) -> String? {
        parse(s).map { $0.formatted(.dateTime.day().month(.abbreviated)) }
    }

    /// "2 March 2021" for a full date, the year alone otherwise.
    static func published(_ s: String?) -> String? {
        guard let s, s.count >= 4 else { return nil }
        if s.count >= 10, let d = parse(s) { return d.formatted(.dateTime.day().month(.wide).year()) }
        return String(s.prefix(4))
    }
}
