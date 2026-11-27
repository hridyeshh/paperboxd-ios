import SwiftUI

/// AppLeaderboard 01–04, "The Reading Order": your ink card first, six scope
/// chips, a quiet podium for the top three, then rows with mono values. Your
/// own row is surface-2, says how far the next reader is, and pins above the
/// dock when it scrolls away.
struct LeaderboardView: View {
    @StateObject private var vm: LeaderboardViewModel
    @State private var path = NavigationPath()
    @State private var myRowVisible = true
    @State private var showRanking = false
    @Environment(\.selectTab) private var selectTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(viewer: User) {
        _vm = StateObject(wrappedValue: LeaderboardViewModel(viewer: viewer))
    }

    #if DEBUG
    init(preview viewModel: LeaderboardViewModel) {
        _vm = StateObject(wrappedValue: viewModel)
    }
    #endif

    private var myID: String? { vm.myStats?.userID }
    private var myIndex: Int? { vm.entries.firstIndex { $0.userID == myID } }
    private var top3: [LeaderboardEntry] { vm.entries.count >= 3 ? Array(vm.entries.prefix(3)) : [] }
    private var rows: [(rank: Int, entry: LeaderboardEntry)] {
        let start = top3.isEmpty ? 0 : 3
        return vm.entries.indices.dropFirst(start).map { (vm.tab.rank(vm.entries[$0]) ?? $0 + 1, vm.entries[$0]) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ranked by devotion")
                        .cw(.label)
                        .foregroundStyle(Color.muted)
                        .padding(.horizontal, CW.gutter)
                        .padding(.bottom, 12)
                    scopes
                    if vm.tab != .friends, let me = vm.myStats { meCard(me) }
                    content
                }
                .padding(.bottom, 24)
            }
            .refreshable { await vm.refresh() }
            .minimizesDockOnScroll()
            .safeAreaInset(edge: .bottom, spacing: 0) { pinnedRow }
            .background(Color.paper)
            .navigationTitle("The Reading Order")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if vm.myStats != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showRanking = true } label: { Image(systemName: "info.circle") }
                            .accessibilityLabel("How ranking works")
                    }
                }
            }
            .tint(Color.ink)
            .sheet(isPresented: $showRanking) {
                if let me = vm.myStats {
                    ProfileLevelSheet(progress: ReaderProgress(entry: me))
                        .presentationDetents([.large])
                        .presentationBackground(Color.surface)
                }
            }
            .navigationDestination(for: LBUserDestination.self) { dest in
                ProfileView(username: dest.username, viewer: vm.viewer)
            }
        }
    }

    // MARK: - Scopes

    private var scopes: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LeaderboardTab.allCases) { t in
                    CWChip(title: t.label, isOn: vm.tab == t) { vm.tab = t }
                }
            }
            .padding(.horizontal, CW.gutter)
        }
        .padding(.bottom, 8)
        .sensoryFeedback(.selection, trigger: vm.tab)
    }

    // MARK: - You

    /// Ink card: rank in this scope, level name, XP to the next level, ring, streak.
    private func meCard(_ me: LeaderboardEntry) -> some View {
        let progress = ReaderProgress(entry: me)
        return Button { path.append(LBUserDestination(username: me.username)) } label: {
            HStack(spacing: 14) {
                Text(vm.myRank.map { "#\($0.formatted())" } ?? "—")
                    .font(.geistMono(30, .semibold, relativeTo: .title))
                    .tracking(-1.2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                VStack(alignment: .leading, spacing: 3) {
                    Text("You · \(me.levelName)").cw(.headline).lineLimit(1)
                    Text("\(me.totalXP.formatted()) XP · \(progress.xpToNext.formatted()) to Level \(me.level + 1)")
                        .font(.geistMono(13, relativeTo: .footnote))
                        .monospacedDigit()
                        .opacity(0.72)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(Color.onInk.opacity(0.22), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: progress.ringFill)
                        .stroke(Color.onInk, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(me.level)").font(.geistMono(12, .semibold)).monospacedDigit()
                }
                .frame(width: 34, height: 34)
                if me.currentStreak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.system(size: 13)).foregroundStyle(Color.ember)
                        Text("\(me.currentStreak)").font(.geistMono(14, .semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 30)
                    .background(Color.onInk.opacity(0.14), in: Capsule())
                }
            }
            .foregroundStyle(Color.onInk)
            .padding(16)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You, rank \(vm.myRank.map(String.init) ?? "unranked"), \(me.levelName), \(me.totalXP) XP, \(me.currentStreak) day streak")
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.entries.isEmpty {
            skeleton
        } else if vm.errorMessage != nil, vm.entries.isEmpty {
            CalmState(.error(retry: { Task { await vm.loadEntries() } }))
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
        } else if vm.entries.isEmpty {
            if vm.tab == .friends { noFriends } else {
                CalmState(.empty(title: "No data yet", message: "Start reading to claim your spot.",
                                 actionTitle: "Retry", action: { Task { await vm.loadEntries() } }))
            }
        } else {
            VStack(spacing: 0) {
                if !top3.isEmpty { podium }
                ForEach(rows, id: \.entry.id) { item in
                    row(item.entry, rank: item.rank)
                        .onScrollVisibilityChange(threshold: 0.2) { visible in
                            if item.entry.userID == myID { myRowVisible = visible }
                        }
                }
            }
            // Reflow: rows slide to their new rank when the scope changes.
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .cwOut(CW.d3), value: vm.entries.map(\.id))
        }
    }

    // MARK: - Podium

    /// #2 · #1 · #3; #1 raised on surface-2. No medal colours.
    private var podium: some View {
        HStack(alignment: .bottom, spacing: 10) {
            podiumCard(top3[1], place: 2)
            podiumCard(top3[0], place: 1)
            podiumCard(top3[2], place: 3)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }

    private func podiumCard(_ e: LeaderboardEntry, place: Int) -> some View {
        let first = place == 1
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button { path.append(LBUserDestination(username: e.username)) } label: {
            VStack(spacing: 6) {
                Text("#\(place)").font(.geistMono(12, .semibold)).foregroundStyle(Color.muted)
                AvatarView(url: e.userID == myID ? vm.viewer.avatarURL : nil, size: 44, name: e.username)
                Text(e.userID == myID ? "You" : e.username)
                    .font(.geist(14, .semibold, relativeTo: .subheadline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(short(vm.tab.value(e)) + (vm.tab == .streak ? "d" : ""))
                    .font(.geistMono(15, .semibold, relativeTo: .subheadline))
                    .monospacedDigit()
            }
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity)
            .padding(.top, first ? 22 : 14)
            .padding(.bottom, 12)
            .padding(.horizontal, 8)
            .background(first ? Color.surface2 : Color.surface, in: shape)
            .overlay { if !first { shape.strokeBorder(Color.line, lineWidth: 1) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(place), \(e.username), \(vm.tab.value(e)) \(vm.tab.unit)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Rows

    private func row(_ e: LeaderboardEntry, rank: Int) -> some View {
        let me = e.userID == myID
        return Button { path.append(LBUserDestination(username: e.username)) } label: {
            HStack(spacing: 12) {
                Text("\(rank)")
                    .font(.geistMono(14, .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 34, alignment: .leading)
                // Your own face on surface-2 needs the hairline to stay a circle.
                AvatarView(url: me ? vm.viewer.avatarURL : nil, size: 36, ringColor: me ? .line2 : .clear,
                           ringWidth: me ? 1 : 0, name: e.username)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me ? "You" : e.username)
                        .font(.geist(15, .semibold, relativeTo: .subheadline))
                        .lineLimit(1)
                    Text(me ? [e.levelName, gapLine].compactMap { $0 }.joined(separator: " · ") : e.levelName)
                        .cw(.caption)
                        .fontWeight(.regular)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(short(vm.tab.value(e)))
                        .font(.geistMono(15, .semibold, relativeTo: .subheadline))
                        .monospacedDigit()
                    Text(vm.tab.unit)
                        .font(.geistMono(11, .medium, relativeTo: .caption2))
                        .foregroundStyle(Color.muted)
                }
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 6)
            .frame(minHeight: 60)
            .background(me ? Color.surface2 : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rank), \(me ? "You" : e.username), \(e.levelName), \(vm.tab.value(e)) \(vm.tab.unit)")
        .accessibilityAddTraits(.isButton)
    }

    /// "860 XP behind Rhea": the gap to the reader one place up.
    private var gapLine: String? {
        guard let i = myIndex, i > 0 else { return nil }
        let gap = vm.tab.value(vm.entries[i - 1]) - vm.tab.value(vm.entries[i])
        guard gap > 0 else { return nil }
        let unit = vm.tab == .streak ? (gap == 1 ? "day" : "days") : vm.tab.unit
        return "\(gap.formatted()) \(unit) behind \(vm.entries[i - 1].username)"
    }

    /// Your row, pinned above the dock while the list has it scrolled away.
    @ViewBuilder private var pinnedRow: some View {
        if !myRowVisible, let i = myIndex, i >= top3.count {
            row(vm.entries[i], rank: vm.tab.rank(vm.entries[i]) ?? i + 1)
                .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - States

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 12) {
                    Capsule().fill(Color.surface2).frame(width: 22, height: 12).frame(width: 34, alignment: .leading)
                    Circle().fill(Color.surface2).frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(Color.surface2).frame(width: 130, height: 13)
                        Capsule().fill(Color.surface2).frame(width: 90, height: 10)
                    }
                    Spacer()
                    Capsule().fill(Color.surface2).frame(width: 44, height: 13)
                }
                .pbShimmer()
                .padding(.horizontal, CW.gutter)
                .frame(minHeight: 60)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    /// AppLeaderboard 04: invite, not shame.
    private var noFriends: some View {
        VStack(spacing: 10) {
            HStack(spacing: -10) {
                AvatarView(url: nil, size: 44, name: "?")
                AvatarView(url: nil, size: 44, name: "?")
                AvatarView(url: vm.viewer.avatarURL, size: 44, name: vm.viewer.username)
            }
            .accessibilityHidden(true)
            Text("No friends on the board yet").cw(.title3).foregroundStyle(Color.ink)
            Text("Follow some readers to see how you stack up.").cw(.callout).foregroundStyle(Color.muted)
            HStack(spacing: 8) {
                Button("Find readers") { selectTab(.search) }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                if let name = vm.viewer.username, !name.isEmpty, let url = URL(string: "https://paperboxd.in/u/\(name)") {
                    ShareLink(item: url) { Label("Invite a friend", systemImage: "square.and.arrow.up") }
                        .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                }
            }
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .padding(.horizontal, CW.gutter)
    }

    /// Grouped below 10K ("4,880"), shortened above ("61.2K").
    private func short(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 10_000 { return String(format: "%.1fK", Double(n) / 1_000) }
        return n.formatted()
    }
}

struct LBUserDestination: Hashable {
    let username: String
}
