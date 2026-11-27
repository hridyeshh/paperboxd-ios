import SwiftUI

enum DockTab: String, CaseIterable {
    case home, search, inbox, leaderboard, you

    var label: String {
        switch self {
        case .home:        return "Home"
        case .search:      return "Explore"
        case .inbox:       return "Inbox"
        case .leaderboard: return "Leaderboard"
        case .you:         return "You"
        }
    }

    /// The canvas's 24-grid stroke icons (template SVG image sets).
    var icon: String {
        switch self {
        case .home:        return "TabHome"
        case .search:      return "TabSearch"
        case .inbox:       return "TabInbox"
        case .leaderboard: return "TabTrophy"
        case .you:         return "TabYou"
        }
    }
}

/// Five tabs under the canvas dock. `TabView` keeps each tab alive between
/// switches (its own NavigationStack and scroll); its system bar is hidden and
/// the dock is drawn over it, as the boards draw it, at the user's request.
struct MainTabView: View {
    let user: User
    @EnvironmentObject private var appState: AppState
    @State private var selectedTab: DockTab = .home
    @State private var lastTab: DockTab = .home
    @State private var dock = DockModel()
    @State private var safeBottom: CGFloat = 0
    @State private var showJazy = false
    @State private var jazyQuery = ""
    // Inbox badge on the dock. No push yet: polled while signed in.
    @StateObject private var inbox = InboxModel()
    /// A photo changed in Edit profile; `user` keeps the one from sign-in.
    @State private var newAvatar: String?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(DockTab.home.label, image: DockTab.home.icon, value: .home) {
                tabRoot { HomeView(user: user) }
            }
            Tab(DockTab.inbox.label, image: DockTab.inbox.icon, value: .inbox) {
                tabRoot { MessagesStack(root: .inbox, viewer: user) }
            }
            Tab(DockTab.leaderboard.label, image: DockTab.leaderboard.icon, value: .leaderboard) {
                tabRoot { LeaderboardView(viewer: user) }
            }
            Tab(DockTab.you.label, image: DockTab.you.icon, value: .you) {
                tabRoot {
                    NavigationStack {
                        ProfileView(username: user.username ?? "", viewer: user)
                    }
                }
            }
            Tab(DockTab.search.label, image: DockTab.search.icon, value: .search) {
                tabRoot { SearchView(viewer: user) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .overlay(alignment: .bottom) { chrome }
        .animation(.cwOut(CW.d3), value: dock.hidden)
        .environment(dock)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onChange(of: selectedTab) { old, _ in
            if old != .search { lastTab = old }
            dock.minimized = false
            dock.searchFocused = false
            Task { await inbox.refreshBadge() }
        }
        .environment(\.selectTab, ShellAction { selectedTab = $0 })
        .environment(\.openJazy, ShellAction { jazyQuery = $0; showJazy = true })
        .fullScreenCover(isPresented: $showJazy) {
            JazyView(user: user, initialQuery: jazyQuery)
        }
        // Plus: renewal listener + entitlement check, once per signed-in session.
        .task { PlusStore.shared.start() }
        .task {
            while !Task.isCancelled {
                await inbox.refreshBadge()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        // Celebration cards (shelved / streak / level-up) over everything.
        .overlay { CelebrationOverlayView() }
        // Fusion links, notification taps and the profile list all land here.
        .fullScreenCover(item: $appState.fusionRoute) { route in
            FusionRootView(route: route, user: user)
        }
        .onReceive(NotificationCenter.default.publisher(for: .paperboxdAvatarUpdated)) {
            newAvatar = $0.userInfo?["url"] as? String
        }
    }

    /// One tab's content: no system bar, and room at the bottom so the last
    /// row scrolls clear of the dock (none while a pushed screen hides it).
    private func tabRoot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        BookZoomScope { content() }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: dock.hidden ? 0 : dockClearance)
                    .allowsHitTesting(false)
            }
            .toolbar(.hidden, for: .tabBar)
    }

    /// Dock top above the content's safe bottom, plus 8. Typing in Explore
    /// the dock rides 10 above the keyboard instead.
    private var dockClearance: CGFloat {
        dock.searchFocused ? 62 + 10 + 8 : max(0, 22 + 62 + 8 - safeBottom)
    }

    /// Pip over the dock's trailing end, the dock 22 from the screen's foot.
    @ViewBuilder private var chrome: some View {
        if !dock.hidden {
            let pipHidden = dock.minimized || dock.searchFocused
            VStack(alignment: .trailing, spacing: 16) {
                PipScanButton(action: openJazy)
                    .offset(y: pipHidden ? 24 : 0)
                    .opacity(pipHidden ? 0 : 1)
                    .allowsHitTesting(!pipHidden)
                    .animation(.cwOut(CW.d3), value: pipHidden)
                CoverDock(selection: $selectedTab, lastTab: lastTab, badge: inbox.badge.total,
                          avatar: newAvatar ?? user.avatarURL, name: user.username)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, dock.searchFocused ? 10 : 22)
            // Behind the keyboard like a system bar, except while Explore's field types.
            .ignoresSafeArea(dock.searchFocused ? .container : .all, edges: .bottom)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func openJazy() { jazyQuery = ""; showJazy = true }
}

/// The canvas dock (`.i-tabs`): a glass capsule of Home · Inbox · Leaderboard
/// · You beside a glass search circle. Scrolled, the capsule folds to the
/// active tab. On Explore it becomes the previous tab's circle and the field.
private struct CoverDock: View {
    @Binding var selection: DockTab
    let lastTab: DockTab
    let badge: Int
    /// The You tab is the reader's own face.
    let avatar: String?
    let name: String?
    @Environment(DockModel.self) private var dock
    @FocusState private var fieldFocused: Bool
    @Namespace private var ns

    private static let barTabs: [DockTab] = [.home, .inbox, .leaderboard, .you]
    /// Spring 0.32 / 0.85, as AppHome 02 notes.
    private static let spring = Animation.spring(response: 0.32, dampingFraction: 0.85)

    private var minimized: Bool { dock.minimized && selection != .search }

    var body: some View {
        HStack(spacing: 12) {
            if selection == .search {
                circle(lastTab) { select(lastTab) }
                    .matchedGeometryEffect(id: "lead", in: ns)
                field
                    .matchedGeometryEffect(id: "trail", in: ns)
            } else {
                bar
                    .matchedGeometryEffect(id: "lead", in: ns)
                if minimized { Spacer(minLength: 0) }
                circle(.search) { select(.search) }
                    .matchedGeometryEffect(id: "trail", in: ns)
            }
        }
        .animation(Self.spring, value: selection == .search)
        .animation(Self.spring, value: minimized)
    }

    private func select(_ tab: DockTab) {
        if tab == selection { dock.minimized = false; return }
        withAnimation(Self.spring) { selection = tab }
    }

    // MARK: Capsule

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Self.barTabs, id: \.self) { tab in
                if !minimized || tab == selection { item(tab) }
            }
        }
        .padding(4)
        .frame(maxWidth: minimized ? 62 : .infinity)
        .frame(height: 62)
        .cwGlass(in: Capsule())
    }

    private func item(_ tab: DockTab) -> some View {
        let on = tab == selection
        let count = tab == .inbox ? badge : 0
        return Button { select(tab) } label: {
            VStack(spacing: 2) {
                glyph(tab, on: on)
                    // `.a-badge` at top 3, left 50% + 5 of the item.
                    .overlay(alignment: .topLeading) {
                        if count > 0 { DockBadge(count: count).offset(x: 17, y: minimized ? -12 : -5) }
                    }
                if !minimized {
                    // Fixed like a system tab bar; the large content viewer covers big type.
                    Text(tab.label)
                        .font(.custom(Font.geistName(.semibold), fixedSize: 10))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(on ? Color.ink : Color.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if on { Capsule().fill(Color.surface2).matchedGeometryEffect(id: "pill", in: ns) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityValue(count > 0 ? "\(count) unread" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }

    // MARK: Circles and field

    /// The tab's stroke icon; You is your photo (your initial without one),
    /// ringed in ink when it's the open tab, since a photo can't change tint.
    @ViewBuilder private func glyph(_ tab: DockTab, on: Bool) -> some View {
        if tab == .you {
            AvatarView(url: avatar, size: 24, ringColor: on ? Color.ink : Color.line, ringWidth: on ? 1.5 : 1, name: name)
        } else {
            Image(tab.icon).resizable().frame(width: 24, height: 24)
        }
    }

    private func circle(_ tab: DockTab, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            glyph(tab, on: true)
                .foregroundStyle(Color.ink)
                .frame(width: 62, height: 62)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .cwGlass(in: Circle())
        .accessibilityLabel(tab.label)
        .accessibilityShowsLargeContentViewer()
    }

    private var field: some View {
        @Bindable var dock = dock
        return HStack(spacing: 8) {
            Image(DockTab.search.icon)
                .resizable()
                .frame(width: 20, height: 20)
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            TextField("", text: $dock.query, prompt: Text("Search books or readers").foregroundStyle(Color.muted))
                .font(.geist(17, relativeTo: .body))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .focused($fieldFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { dock.submits += 1 }
            if !dock.query.isEmpty {
                Button { dock.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.muted)
                .frame(minWidth: 32, minHeight: 44)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .contentShape(Capsule())
        .onTapGesture { fieldFocused = true }
        .cwGlass(in: Capsule())
        .onChange(of: fieldFocused) { dock.searchFocused = fieldFocused }
        .onChange(of: dock.searchFocused) { if !dock.searchFocused { fieldFocused = false } }
    }
}

private struct DockBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.custom(Font.geistMonoName(.semibold), fixedSize: 10))
            .foregroundStyle(Color.onInk)
            .padding(.horizontal, 5)
            .frame(minWidth: 16, minHeight: 16)
            .background(Color.ink, in: Capsule())
            .accessibilityHidden(true)
    }
}
