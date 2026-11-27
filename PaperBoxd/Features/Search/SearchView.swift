import SwiftUI

/// Explore (AppExplore): idles on recent searches, shelf chips and a cover
/// grid; its search field sits in the canvas dock (MainTabView). Books ·
/// Readers results act in place, and a query that finds nothing hands over
/// to Ask Jazy.
struct SearchView: View {
    @StateObject private var vm: SearchViewModel
    let viewer: User
    @State private var searchPath = NavigationPath()
    @Environment(\.openJazy) private var openJazy
    @Environment(DockModel.self) private var dock: DockModel?

    init(viewer: User) {
        self.viewer = viewer
        _vm = StateObject(wrappedValue: SearchViewModel())
    }

    #if DEBUG
    init(viewer: User, preview viewModel: SearchViewModel) {
        self.viewer = viewer
        _vm = StateObject(wrappedValue: viewModel)
    }
    #endif

    var body: some View {
        NavigationStack(path: $searchPath) {
            VStack(spacing: 0) {
                if dock?.searchFocused == true && !vm.suggestions.isEmpty { suggestions }
                if vm.showsResults { results } else { idle }
            }
            .background(Color.paper)
            .navigationTitle("Explore")
            .navigationBarTitleDisplayMode(.large)
            // The field lives in the dock (MainTabView); mirror it both ways.
            .onChange(of: dock?.query) { if let q = dock?.query, q != vm.query { vm.query = q } }
            .onChange(of: dock?.submits) { vm.submit() }
            .onChange(of: vm.query) {
                if dock?.query != vm.query { dock?.query = vm.query }
                vm.onQueryChanged()
            }
            .tint(Color.ink)
            .cwToast($vm.toastMessage)
            .navigationDestination(for: String.self) { bookId in
                BookDetailView(bookId: bookId, user: viewer).bookZoomDestination(bookId)
            }
            .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
            .navigationDestination(for: ProfileDestination.self) { dest in
                ProfileView(username: dest.username, viewer: viewer)
            }
        }
    }

    /// AppExplore 02: recent searches that continue the typed text, while typing.
    private var suggestions: some View {
        VStack(spacing: 0) {
            ForEach(vm.suggestions, id: \.self) { term in
                Button {
                    vm.query = term
                    vm.submit()
                    dock?.searchFocused = false
                } label: {
                    HStack(spacing: 12) {
                        Image(DockTab.search.icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(Color.muted)
                        Text(term)
                            .font(.geist(16, .medium, relativeTo: .body))
                            .foregroundStyle(Color.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, CW.gutter)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: - Idle: recent, shelf chips, cover grid

    private var idle: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(vm.availableShelves, id: \.self) { s in
                            CWChip(title: s.label, isOn: s == vm.shelf) { vm.shelf = s }
                        }
                    }
                    .padding(.horizontal, CW.gutter)
                }
                .sensoryFeedback(.selection, trigger: vm.shelf)
                .padding(.bottom, 10)

                if !vm.recentSearches.isEmpty { recent }

                if let shelf = vm.shelf {
                    SectionHeader(eyebrow: shelf.label, title: shelf.title)
                        .padding(.horizontal, CW.gutter)
                        .padding(.bottom, 12)
                    grid(shelf)
                } else {
                    gridSkeleton
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .refreshable {
            if vm.shelf == .discover { await vm.shuffleWall() }
        }
        .scrollDismissesKeyboard(.immediately)
        .minimizesDockOnScroll()
        .task { await vm.loadShelvesIfNeeded() }
        .task { await vm.loadWallIfNeeded() }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent").cw(.label).foregroundStyle(Color.muted)
                Spacer()
                Button("Clear") { vm.clearHistory() }
                    .font(.geist(13, .medium, relativeTo: .footnote))
                    .foregroundStyle(Color.muted)
                    .frame(minHeight: 32)
            }
            WrappedFlowRow(spacing: 8) {
                ForEach(vm.recentSearches, id: \.self) { term in
                    CWChip(title: term, soft: true) {
                        vm.query = term
                        vm.submit()
                    }
                    .contextMenu {
                        Button(role: .destructive) { vm.removeFromHistory(term) } label: {
                            Label("Remove", systemImage: "xmark")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private func grid(_ shelf: ExploreShelf) -> some View {
        let items = vm.items(for: shelf)
        if shelf == .discover && items.isEmpty && !vm.isLoadingWall {
            CalmState(.error(retry: { Task { await vm.loadWallIfNeeded() } }))
                .padding(.horizontal, CW.gutter)
        } else if items.isEmpty {
            gridSkeleton
        } else {
            LazyVGrid(columns: Self.columns, spacing: 16) {
                ForEach(items) { item in
                    NavigationLink(value: item.id) {
                        GridCoverCell(url: item.coverURL, title: item.title, author: item.authorLine)
                            .bookZoomSource(item.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .onAppear {
                        if shelf == .discover, item.id == items.last?.id {
                            Task { await vm.loadMoreWall() }
                        }
                    }
                }
            }
            .padding(.horizontal, CW.gutter)
            if shelf == .discover && vm.isLoadingMoreWall {
                PBSpinner().frame(maxWidth: .infinity).padding(.vertical, 16)
            }
        }
    }

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    private var gridSkeleton: some View {
        LazyVGrid(columns: Self.columns, spacing: 16) {
            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: CW.coverRadius).fill(Color.surface2)
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .pbShimmer()
                    .clipShape(RoundedRectangle(cornerRadius: CW.coverRadius))
            }
        }
        .padding(.horizontal, CW.gutter)
        .accessibilityLabel("Loading")
    }

    // MARK: - Results

    private var results: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picker("Search for", selection: $vm.searchType) {
                    ForEach(SearchType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .onChange(of: vm.searchType) { vm.onTypeChanged() }

                if vm.isSearching {
                    rowSkeleton
                } else if vm.searchType == .readers {
                    if vm.users.isEmpty { nothingFound(offerJazy: false) } else { readerRows }
                } else {
                    if vm.books.isEmpty { nothingFound(offerJazy: true) } else { bookRows }
                }
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private var bookRows: some View {
        LazyVStack(spacing: 0) {
            ForEach(vm.books) { book in
                Button { searchPath.append(book.id) } label: {
                    BookSearchResultRow(book: book, added: vm.addedIDs.contains(book.id)) {
                        Task { await vm.addToTBR(book, username: viewer.username) }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var readerRows: some View {
        LazyVStack(spacing: 0) {
            ForEach(vm.users) { user in
                Button { searchPath.append(ProfileDestination(username: user.username)) } label: {
                    UserSearchResultRow(user: user, isMe: user.id == viewer.id, busy: vm.following.contains(user.username)) {
                        Task { await vm.toggleFollow(user) }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var rowSkeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: CW.coverRadius).fill(Color.surface2).frame(width: 48, height: 72)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(Color.surface2).frame(width: 180, height: 14)
                        Capsule().fill(Color.surface2).frame(width: 120, height: 11)
                    }
                    Spacer()
                }
                .pbShimmer()
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Searching")
    }

    /// Never a dead end: on Books, the words go to Ask Jazy as a label.
    private func nothingFound(offerJazy: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .frame(width: 72, height: 108)
                    .overlay(Image(systemName: "magnifyingglass").font(.system(size: 20)).foregroundStyle(Color.muted))
                    .accessibilityHidden(true)
                Text("Nothing found").cw(.title3).foregroundStyle(Color.ink)
                Text("No title, author or reader matches that.").cw(.callout).foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
            .padding(.bottom, 32)

            if offerJazy {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        PipFace().pipSized(30)
                        Text("Describe it instead").cw(.headline).foregroundStyle(Color.ink)
                    }
                    Text("Ask Jazy reads a feeling, not a title: “a quiet book about a lighthouse keeper”.")
                        .cw(.callout).foregroundStyle(Color.ink2)
                    Button { openJazy(vm.query.trimmingCharacters(in: .whitespacesAndNewlines)) } label: {
                        HStack(spacing: 6) { Text("Ask Jazy"); Image(systemName: "arrow.right") }
                    }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .lg, fullWidth: true))
                }
                .padding(18)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                .padding(.horizontal, CW.gutter)
            }
        }
    }
}

struct ProfileDestination: Hashable {
    let username: String
}
