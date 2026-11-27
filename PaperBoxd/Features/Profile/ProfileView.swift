import SwiftUI

/// AppProfile 01–10: you, or another reader. Native bar (the name moves into
/// it on scroll), the header, Top 4, reading now, the heatmap, Wrapped and
/// Fusions (own), then four segmented tabs that pin under the bar.
struct ProfileView: View {
    @StateObject private var vm: ProfileViewModel
    @StateObject private var fusions = FusionsModel()
    @State private var showFollows = false
    @State private var followMode: FollowListMode = .followers
    @State private var showShareProfile = false
    @State private var showChat = false
    @State private var showFusion = false
    @State private var fusionAfterSettings = false
    @Namespace private var wrappedZoom
    @State private var sendRef: AttachmentRef?
    @State private var showEdit = false
    @State private var showSettings = false
    @State private var showCreateList = false
    /// A list made in the New list sheet; opened once the sheet has gone.
    @State private var createdList: ListNav?
    @State private var openList: ListNav?
    @State private var diarySheet: DiaryNavItem?
    @State private var thoughtShare: DiaryEntry?
    @StateObject private var wrappedShelf = WrappedShelfModel()
    /// The Wrapped volume opened from the card; a nil month is the one being written.
    @State private var openWrapped: WrappedOpen?
    @State private var showSmartTBR = false
    @State private var showLevelSheet = false
    @State private var showReportUser = false
    @State private var showBlockConfirm = false
    @State private var showUnfollowConfirm = false
    @State private var titleInBar = false
    @EnvironmentObject private var appState: AppState

    /// Pushed pages for the profile tabs' "Show more" buttons.
    enum FullList: String, Identifiable, Hashable {
        case bookshelf, tbr
        var id: String { rawValue }
    }

    init(username: String, viewer: User) {
        _vm = StateObject(wrappedValue: ProfileViewModel(username: username, viewer: viewer))
    }

    #if DEBUG
    init(preview viewModel: ProfileViewModel) {
        _vm = StateObject(wrappedValue: viewModel)
    }
    #endif

    var body: some View {
        content
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle(titleInBar ? (vm.profile?.displayName ?? "") : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .navigationDestination(for: String.self) { bookId in
                BookDetailView(bookId: bookId, user: vm.viewerUser).bookZoomDestination(bookId)
            }
            .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
            .navigationDestination(for: ListNav.self) { nav in
                ListDetailView(nav: nav, viewer: vm.viewerUser)
            }
            .navigationDestination(for: FullList.self) { fullListPage($0) }
            .navigationDestination(for: DiaryRoute.self) { _ in DiaryView(user: vm.viewerUser) }
            .cwToast($vm.toastMessage)
            .sensoryFeedback(trigger: vm.profile?.isFollowing) { old, new in
                old == false && new == true ? .success : nil
            }
            .sensoryFeedback(.warning, trigger: vm.isBlocked) { _, new in new }
            .task { if vm.isOwnProfile && !fusions.loaded { await fusions.load() } }
            .task { if vm.isOwnProfile { await wrappedShelf.load(username: vm.profileUsername) } }
            .onReceive(NotificationCenter.default.publisher(for: .diaryEntryDeleted)) { note in
                if let id = note.object as? String { vm.handleDeletedEntry(id) }
            }
            // Likes, reposts, follow-ups and deletes all happen inside the sheet;
            // reloading on close keeps counts and "Show this thread" honest.
            .sheet(item: $diarySheet, onDismiss: { Task { await vm.reloadThoughts() } }) { nav in
                DiaryEntryDetailView(entry: nav.entry, viewer: vm.viewerUser, compose: nav.compose)
            }
            .sheet(item: $thoughtShare) { entry in
                ThoughtShareSheet(entry: entry).presentationDetents([.large])
            }
            .sheet(isPresented: $showLevelSheet) {
                if let progress = vm.progress {
                    ProfileLevelSheet(progress: progress, isOwnProfile: vm.isOwnProfile)
                }
            }
            .sheet(isPresented: $showFollows) {
                if let profile = vm.profile {
                    FollowListsSheet(username: profile.username, followersCount: profile.followersCount,
                                     followingCount: profile.followingCount, mode: followMode, viewer: vm.viewerUser)
                }
            }
            .sheet(isPresented: $showShareProfile) {
                if let profile = vm.profile {
                    ShareProfileSheet(username: profile.username, displayName: profile.displayName,
                                      avatarURL: profile.avatarURL, profileID: vm.isOwnProfile ? nil : profile.id)
                }
            }
            .sheet(isPresented: $showEdit) {
                if let profile = vm.profile {
                    EditProfileView(profile: profile) {
                        Task { await vm.fetchAll() }
                    }
                }
            }
            // One sheet at a time: the Fusion window opens once Settings has gone,
            // and a Fusion story once the window has.
            .sheet(isPresented: $showSettings, onDismiss: {
                if fusionAfterSettings { fusionAfterSettings = false; showFusion = true }
            }) {
                if let profile = vm.profile {
                    SettingsView(profile: profile, onSignOut: {
                        showSettings = false
                        appState.signOut()
                    }, onCreateFusion: {
                        fusionAfterSettings = true
                        showSettings = false
                    })
                }
            }
            .sheet(isPresented: $showCreateList, onDismiss: {
                if let list = createdList { createdList = nil; openList = list }
            }) {
                CreateListSheet(username: vm.profileUsername) { list in
                    vm.ownLists.insert(list, at: 0)
                    createdList = ListNav(listId: list.id, username: list.username)
                }
            }
            .navigationDestination(item: $openList) { nav in
                ListDetailView(nav: nav, viewer: vm.viewerUser)
            }
            .sheet(isPresented: $showReportUser) {
                ReportUserSheet(username: vm.profileUsername) { reason in
                    Task { await vm.reportUser(reason: reason) }
                }
            }
            .fullScreenCover(item: $openWrapped) { open in
                WrappedView(month: open.month, preloaded: open.month == nil ? wrappedShelf.current : nil)
                    .navigationTransition(.zoom(sourceID: "wrapped", in: wrappedZoom))
            }
            .fullScreenCover(isPresented: $showChat) {
                MessagesStack(root: .chat(username: vm.profileUsername), viewer: vm.viewerUser)
            }
            .sheet(item: $sendRef) { SendSheetView(attachment: $0) }
            .sheet(isPresented: $showFusion, onDismiss: { Task { await fusions.load() } }) {
                FusionCreateSheet(model: fusions)
            }
            .fullScreenCover(isPresented: $showSmartTBR) {
                SmartTBRView(user: vm.viewerUser)
            }
            .confirmationDialog("Unfollow @\(vm.profileUsername)?", isPresented: $showUnfollowConfirm, titleVisibility: .visible) {
                Button("Unfollow", role: .destructive) { Task { await vm.toggleFollow() } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Block user?", isPresented: $showBlockConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Block", role: .destructive) { Task { await vm.blockUser() } }
            } message: {
                Text("They won't be able to follow you, and you'll stop seeing each other's reviews.")
            }
    }

    // MARK: - Bar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if vm.isOwnProfile {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showShareProfile = true } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Share profile")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Share profile", systemImage: "square.and.arrow.up") { showShareProfile = true }
                    if let id = vm.profile?.id {
                        Button("Send profile", systemImage: "paperplane") {
                            sendRef = AttachmentRef(kind: AttachKind.profile, refID: id)
                        }
                    }
                    Divider()
                    Button("Report user", systemImage: "flag") { showReportUser = true }
                    if !vm.isBlocked {
                        Button("Block user", systemImage: "hand.raised", role: .destructive) { showBlockConfirm = true }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.profile == nil {
            BookLoader(width: 56).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let err = vm.errorMessage, vm.profile == nil {
            CalmState(.error(message: err, retry: { Task { await vm.retry() } }))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let profile = vm.profile {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ProfileHeaderView(
                        profile: profile,
                        booksCount: vm.shelfTotal,
                        isOwnProfile: vm.isOwnProfile,
                        isFollowLoading: vm.isFollowLoading,
                        streak: vm.streak,
                        progress: vm.progress,
                        isBlocked: vm.isBlocked,
                        onFollow: {
                            if profile.isFollowing == true { showUnfollowConfirm = true } else { Task { await vm.toggleFollow() } }
                        },
                        onEdit: { showEdit = true },
                        onFollowers: { followMode = .followers; showFollows = true },
                        onFollowing: { followMode = .following; showFollows = true },
                        onShare: { showShareProfile = true },
                        onMessage: { showChat = true },
                        onUnblock: { Task { await vm.unblockUser() } },
                        onLevel: { showLevelSheet = true }
                    )
                    .padding(.top, 8)

                    if vm.isBlocked {
                        lockCard(icon: "hand.raised", title: "You blocked @\(profile.username)",
                                 message: "They can't follow or message you, and you won't see each other's reviews.")
                    } else if profile.canView == false && !vm.isOwnProfile {
                        // Private account: counts stay, shelves give way to the lock card.
                        lockCard(icon: "lock", title: "This account is private",
                                 message: (profile.hasRequested ?? false)
                                    ? "\(profile.displayName) has to approve your request before you can see their shelves, thoughts and lists."
                                    : "Follow \(profile.displayName) to see their shelves, thoughts and lists.")
                    } else {
                        aboveTabs(profile)
                        Section {
                            tabContent.padding(.bottom, 40)
                        } header: {
                            tabPicker
                        }
                    }
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top > 56
            } action: { _, past in
                withAnimation(.cwOut(CW.d2)) { titleInBar = past }
            }
            .refreshable { await vm.fetchAll() }
            .minimizesDockOnScroll()
        }
    }

    @ViewBuilder
    private func aboveTabs(_ profile: UserProfile) -> some View {
        let first = firstName(of: profile)
        if !vm.favoriteBooks.isEmpty {
            FavouriteFourView(books: vm.favoriteBooks,
                              title: vm.isOwnProfile ? "Four books I love." : "\(first)'s four.")
                .padding(.top, 22)
        }
        if let book = vm.lastLoggedBook ?? vm.currentlyReadingFallback {
            NavigationLink(value: book.bookID) {
                LastLoggedBookCard(book: book, label: vm.isOwnProfile ? "Reading now" : "\(first) is reading")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 16)
        }
        if let activity = vm.activity {
            ReadingHeatmapView(activity: activity, selectedYear: vm.activityYear,
                               onSelectYear: { vm.selectActivityYear($0) })
                .padding(.horizontal, CW.gutter)
                .padding(.top, 24)
        }
        if vm.isOwnProfile {
            WrappedEntryCard(model: wrappedShelf,
                             onOpen: { openWrapped = WrappedOpen(month: nil) },
                             onOpenMonth: { openWrapped = WrappedOpen(month: $0) })
                .matchedTransitionSource(id: "wrapped", in: wrappedZoom)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 22)
            fusionsSection.padding(.top, 26)
        }
    }

    private var tabPicker: some View {
        Picker("Profile tab", selection: Binding(get: { vm.selectedTab }, set: { vm.onTabSelected($0) })) {
            ForEach(ProfileTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.paper)
        .padding(.top, 18)
        .sensoryFeedback(.selection, trigger: vm.selectedTab)
    }

    private func lockCard(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(Color.ink)
                .frame(width: 52, height: 52)
                .background(Color.surface2, in: Circle())
                .accessibilityHidden(true)
            Text(title).cw(.title3).foregroundStyle(Color.ink).multilineTextAlignment(.center)
            Text(message).cw(.callout).foregroundStyle(Color.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .padding(.horizontal, CW.gutter)
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Fusions (own)

    private var fusionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Fusions").cw(.title3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                Text("Two tastes. One discovery.").cw(.footnote).foregroundStyle(Color.muted)
            }
            .padding(.horizontal, CW.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(fusions.list.fusions) { fusion in
                        Button { appState.fusionRoute = .fusion(id: fusion.id, introFrom: nil) } label: {
                            fusionTile(fusion)
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showFusion = true } label: {
                        VStack(spacing: 6) {
                            // Your ink, and a dashed space for theirs.
                            ZStack {
                                Circle().fill(StoryInk.you.bright).frame(width: 28, height: 28).offset(x: -8)
                                Circle().strokeBorder(StoryInk.them.bright, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                                    .frame(width: 28, height: 28).offset(x: 8)
                            }
                            .frame(width: 46, height: 28)
                            .accessibilityHidden(true)
                            // AppFusion 01: a live link waits here until someone opens it.
                            Text(fusions.list.invite == nil ? "Create a Fusion" : "Waiting for them to open it")
                                .font(.geist(12, .medium, relativeTo: .caption)).multilineTextAlignment(.center)
                                .padding(.horizontal, 6)
                        }
                        .foregroundStyle(Color.muted)
                        .frame(width: 104, height: 104)
                        .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous).strokeBorder(Color.line2, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, CW.gutter)
            }
        }
    }

    private func fusionTile(_ fusion: FusionSummary) -> some View {
        VStack(spacing: 6) {
            // The two inks, overlapping as far as the score goes.
            Overprint(score: fusion.score ?? 30, diameter: 30, meet: false)
                .frame(height: 30)
                .accessibilityHidden(true)
            // Low data has no score; the tile just says who.
            if let score = fusion.score {
                Text("\(score)%").font(.geistMono(15, .semibold, relativeTo: .callout)).foregroundStyle(Color.ink)
            }
            Text("with \(fusion.them.first.isEmpty ? fusion.them.username : fusion.them.first)")
                .font(.geist(12, relativeTo: .caption))
                .foregroundStyle(Color.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(width: 104, height: 104)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Tabs

    @ViewBuilder
    private var tabContent: some View {
        switch vm.selectedTab {
        case .bookshelf:
            ShelfGridView(
                books: vm.shelfBooks,
                isLoading: vm.isLoadingShelf,
                limit: 12,
                showMore: .bookshelf,
                onAppearItem: { await vm.fetchShelfIfNeeded(item: $0) }
            )
        case .diary:
            if vm.isOwnProfile {
                NavigationLink(value: DiaryRoute()) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your reading log").cw(.label).foregroundStyle(Color.muted)
                            Text("The Diary.").cw(.headline).foregroundStyle(Color.ink)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.muted)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 16)
            }
            DiaryListView(
                entries: vm.diaryEntries,
                isLoading: vm.isLoadingDiary,
                viewerUsername: vm.viewerUser.username,
                onAppearItem: { await vm.fetchDiaryIfNeeded(item: $0) },
                onOpen: { diarySheet = DiaryNavItem(entry: $0) },
                onContinue: { diarySheet = DiaryNavItem(entry: $0, compose: true) },
                onShare: { thoughtShare = $0 }
            )
        case .lists:
            ListsTabView(
                ownLists: vm.ownLists,
                savedLists: vm.savedLists,
                isOwnProfile: vm.isOwnProfile,
                username: vm.profileUsername,
                onCreate: { showCreateList = true }
            )
        case .tbr:
            VStack(alignment: .leading, spacing: 0) {
                // Smart TBR — own profile only; Jazy picks from your own pile.
                if vm.isOwnProfile && !vm.tbrItems.isEmpty {
                    Button { showSmartTBR = true } label: {
                        HStack(spacing: 12) {
                            PipGlyph(blink: false, gaze: 0, excited: false, thinking: false)
                                .pipSized(26)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Plus").cw(.label).foregroundStyle(Color.muted)
                                Text("What should I read next?").cw(.headline).foregroundStyle(Color.ink)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 16)
                }
                if !vm.tbrItems.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("To Be Read").cw(.title3).foregroundStyle(Color.ink)
                        Text("\(vm.tbrItems.count)")
                            .font(.geistMono(19, .medium, relativeTo: .title3))
                            .foregroundStyle(Color.muted)
                    }
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 16)
                }
                TBRGridView(
                    items: vm.tbrItems,
                    isLoading: vm.isLoadingTBR,
                    emptyMessage: "Nothing on the TBR list yet",
                    limit: 12,
                    showMore: .tbr
                )
            }
        }
    }

    /// Full grid pushed from a tab's "Show more". Shares the view model, so the
    /// bookshelf page keeps the existing infinite pagination.
    @ViewBuilder
    private func fullListPage(_ which: FullList) -> some View {
        ScrollView {
            switch which {
            case .bookshelf:
                ShelfGridView(
                    books: vm.shelfBooks,
                    isLoading: vm.isLoadingShelf,
                    onAppearItem: { await vm.fetchShelfIfNeeded(item: $0) }
                )
            case .tbr:
                TBRGridView(
                    items: vm.tbrItems,
                    isLoading: vm.isLoadingTBR,
                    emptyMessage: "Nothing on the TBR list yet"
                )
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(which == .bookshelf ? "Bookshelf" : "To Be Read")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Helpers

    private func firstName(of profile: UserProfile) -> String {
        profile.displayName.split(separator: " ").first.map(String.init) ?? profile.username
    }
}

/// Which Wrapped volume the profile card opened.
struct WrappedOpen: Identifiable {
    /// "YYYY-MM"; nil is the month being written.
    let month: String?
    var id: String { month ?? "current" }
}

// MARK: - Share

struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
