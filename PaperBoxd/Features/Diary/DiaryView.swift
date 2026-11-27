import SwiftUI

/// Pushes your Diary from the profile's Thoughts tab.
struct DiaryRoute: Hashable {}

/// AppWrite 05: your thoughts by month and day — mono day numbers, a cover,
/// stars, and small marks for liked, reposted and private. Pushed onto the
/// profile's stack, so it uses that stack's book and author destinations.
struct DiaryView: View {
    @StateObject private var vm: DiaryViewModel
    @State private var diarySheet: DiaryNavItem?

    init(user: User) {
        _vm = StateObject(wrappedValue: DiaryViewModel(user: user))
    }

    #if DEBUG
    init(preview viewModel: DiaryViewModel) {
        _vm = StateObject(wrappedValue: viewModel)
    }
    #endif

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Your reading log").cw(.label).foregroundStyle(Color.muted)
                    .padding(.horizontal, CW.gutter)
                content
            }
            .padding(.bottom, 48)
        }
        .refreshable { await vm.refresh() }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle("The Diary.")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $diarySheet) { nav in
            DiaryEntryDetailView(entry: nav.entry, viewer: vm.user)
        }
        .onReceive(NotificationCenter.default.publisher(for: .diaryEntryCreated)) { note in
            if let entry = note.object as? DiaryEntry { vm.handleNewEntry(entry) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .diaryEntryDeleted)) { note in
            if let id = note.object as? String { vm.handleDeletedEntry(id) }
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.entries.isEmpty {
            skeleton
        } else if let err = vm.errorMessage, vm.entries.isEmpty {
            CalmState(.error(message: err) { Task { await vm.refresh() } })
                .padding(.horizontal, CW.gutter).padding(.top, 24)
        } else if vm.entries.isEmpty {
            CalmState(.empty(title: "No diary entries yet.", message: "Mark a book as read to write your first entry."))
                .padding(.top, 24)
        } else {
            ForEach(DiaryMonth.group(vm.entries)) { month in
                HStack(alignment: .firstTextBaseline) {
                    Text(month.title).cw(.title3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(month.entries.count) \(month.entries.count == 1 ? "entry" : "entries")")
                        .font(.geistMono(13, relativeTo: .footnote)).monospacedDigit().foregroundStyle(Color.muted)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 18)
                .padding(.bottom, 6)
                ForEach(month.entries, id: \.rowKey) { entry in
                    Button { diarySheet = DiaryNavItem(entry: entry) } label: { DiaryDayRow(entry: entry) }
                        .buttonStyle(.plain)
                        .onAppear { Task { await vm.loadMoreIfNeeded(item: entry) } }
                }
            }
        }
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { _ in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.surface2).frame(width: 36, height: 38)
                    RoundedRectangle(cornerRadius: CW.coverRadius).fill(Color.surface2).frame(width: 40, height: 60)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 4).fill(Color.surface2).frame(height: 14)
                        RoundedRectangle(cornerRadius: 4).fill(Color.surface2).frame(width: 80, height: 11)
                    }
                }
                .pbShimmer()
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 10)
            }
        }
        .padding(.top, 18)
        .accessibilityLabel("Loading")
    }
}

/// Entries of one calendar month, newest first, keyed "2026-11".
private struct DiaryMonth: Identifiable {
    let id: String
    let title: String
    var entries: [DiaryEntry]

    static func group(_ entries: [DiaryEntry]) -> [DiaryMonth] {
        var out: [DiaryMonth] = []
        for e in entries {
            let date = ISO8601.parse(e.createdAt) ?? .distantPast
            let c = Calendar.current.dateComponents([.year, .month], from: date)
            let key = "\(c.year ?? 0)-\(c.month ?? 0)"
            if out.last?.id == key {
                out[out.count - 1].entries.append(e)
            } else {
                out.append(DiaryMonth(id: key, title: date.formatted(.dateTime.month(.wide).year()), entries: [e]))
            }
        }
        return out
    }
}

/// `dy-row`: the day, the cover, the book and stars, and the marks.
private struct DiaryDayRow: View {
    let entry: DiaryEntry

    private var date: Date? { ISO8601.parse(entry.createdAt) }

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(date.map { $0.formatted(.dateTime.day(.twoDigits)) } ?? "–")
                    .font(.geistMono(22, .semibold, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
                Text(date.map { $0.formatted(.dateTime.weekday(.abbreviated)) } ?? "")
                    .font(.geistMono(10, .medium, relativeTo: .caption2))
                    .tracking(1)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.muted)
            }
            .frame(width: 36)

            if let book = entry.book {
                BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius)
            } else {
                RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1)
                    .frame(width: 40, height: 60)
                    .overlay(Image(systemName: "text.quote").font(.system(size: 13)).foregroundStyle(Color.muted))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.book?.title ?? entry.title ?? entry.plainTextPreview)
                    .font(.geist(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                if let r = entry.rating, r > 0 {
                    StarRow(rating: Double(r), size: 11)
                } else if entry.book != nil || entry.title != nil {
                    Text(entry.plainTextPreview).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if entry.isLiked { Image(systemName: "heart") }
                if entry.isReposted { Image(systemName: "arrow.2.squarepath") }
                if entry.isPrivate { Image(systemName: "lock") }
            }
            .font(.system(size: 12))
            .foregroundStyle(Color.muted)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, CW.gutter) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(accessibilityMarks)
    }

    private var accessibilityMarks: String {
        [entry.rating.map { "\($0) stars" }, entry.isLiked ? "Liked" : nil, entry.isReposted ? "Reposted" : nil, entry.isPrivate ? "Private" : nil]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
