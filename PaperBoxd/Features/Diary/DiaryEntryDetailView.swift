import SwiftUI

struct DiaryNavItem: Hashable, Identifiable {
    let entry: DiaryEntry
    /// Open with the "Add to thread" box focused.
    var compose = false
    var id: String { entry.rowKey }
    static func == (lhs: DiaryNavItem, rhs: DiaryNavItem) -> Bool { lhs.id == rhs.id && lhs.compose == rhs.compose }
    func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(compose) }
}

/// A thought and its thread: every post in writing order joined by a line,
/// with a composer under the last one for the author.
struct DiaryEntryDetailView: View {
    let entry: DiaryEntry
    let viewer: User
    var compose = false

    @State private var thread: [DiaryEntry]
    @State private var isLoading = true
    @State private var draft = ""
    @State private var isPosting = false
    @State private var postError: String?
    @State private var shareTarget: ShareTarget?
    @State private var deleteTarget: DiaryEntry?
    @State private var deleteError: String?
    @State private var reportTarget: DiaryEntry?
    /// Set after posting a follow-up — not on load, which must open at the first thought.
    @State private var scrollToComposer = false
    @FocusState private var composerFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private struct ShareTarget: Identifiable {
        let entry: DiaryEntry
        let label: String?
        var id: String { entry.id }
    }

    init(entry: DiaryEntry, viewer: User, compose: Bool = false) {
        self.entry = entry
        self.viewer = viewer
        self.compose = compose
        _thread = State(initialValue: [entry])
    }

    private var root: DiaryEntry { thread[0] }
    private var isOwnThread: Bool { viewer.username?.lowercased() == root.username.lowercased() }
    private var isThread: Bool { thread.count > 1 }

    var body: some View {
        NavigationStack {
            dialogs(chrome(threadScroll))
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // The app is light-only; sheets don't inherit the root's scheme.
    }

    private var threadScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    RootThought(entry: root, viewer: viewer, threadLabel: isThread ? "1/\(thread.count)" : nil,
                                onShare: { shareTarget = ShareTarget(entry: root, label: isThread ? "1/\(thread.count)" : nil) })
                    ForEach(Array(thread.enumerated()).dropFirst(), id: \.element.id) { idx, item in
                        threadItem(item, at: idx)
                    }
                    if isLoading && thread.count == 1 {
                        PBSpinner().frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: scrollToComposer) { _, go in
                guard go else { return }
                withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                scrollToComposer = false
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isOwnThread { composer }
        }
    }

    private func threadItem(_ item: DiaryEntry, at idx: Int) -> ThreadItem {
        let label = "\(idx + 1)/\(thread.count)"
        return ThreadItem(
            entry: item,
            label: label,
            viewer: viewer,
            onShare: { shareTarget = ShareTarget(entry: item, label: label) },
            onDelete: { deleteTarget = item },
            onReport: { reportTarget = item }
        )
    }

    private func chrome<V: View>(_ content: V) -> some View {
        content
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle(isThread ? "Thread" : "Thought")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if isOwnThread {
                            Button(role: .destructive) { deleteTarget = root } label: {
                                Label(isThread ? "Delete thread" : "Delete", systemImage: "trash")
                            }
                        } else {
                            Button { reportTarget = root } label: { Label("Report", systemImage: "flag") }
                        }
                    } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("More")
                }
            }
            .tint(Color.ink)
            .navigationDestination(for: String.self) { bookId in
                BookDetailView(bookId: bookId, user: viewer)
            }
            .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
            .task { await loadThread() }
            .sheet(item: $shareTarget) { target in
                ThoughtShareSheet(entry: target.entry, threadLabel: target.label)
                    .presentationDetents([.large])
            }
    }

    private var deletesWholeThread: Bool { deleteTarget?.id == root.id && isThread }

    private func dialogs<V: View>(_ content: V) -> some View {
        content
            .alert(
                deletesWholeThread ? "Delete this thread?" : "Delete this thought?",
                isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })
            ) {
                Button("Delete", role: .destructive) {
                    if let t = deleteTarget { Task { await delete(t) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(deletesWholeThread
                     ? "The first thought takes the whole thread with it. This can't be undone."
                     : "This can't be undone.")
            }
            .alert("Couldn't delete", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteError ?? "")
            }
            .alert("Couldn't add to thread", isPresented: Binding(get: { postError != nil }, set: { if !$0 { postError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(postError ?? "")
            }
            .confirmationDialog(
                "Report thought",
                isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }),
                titleVisibility: .visible
            ) {
                ForEach(ModerationService.reportReasons, id: \.self) { reason in
                    Button(reason) {
                        guard let id = reportTarget?.id else { return }
                        Task { try? await ModerationService.report(contentType: "thought", contentID: id, reason: reason) }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
    }

    // MARK: - Composer

    /// `ib-comp`: a round field and an ink send circle, pinned over the keyboard.
    private var composer: some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            if composerFocused {
                Text(root.isPrivate ? "Private, like the rest of the thread" : "Joins the thread under the same book")
                    .cw(.caption).foregroundStyle(Color.muted)
                    .padding(.leading, 16)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("", text: $draft, prompt: fieldPrompt("Add to this thread…"), axis: .vertical)
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .tint(Color.ink)
                    .lineLimit(1...6)
                    .focused($composerFocused)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line2, lineWidth: 1))
                Button { Task { await post() } } label: {
                    Group {
                        if isPosting { PBSpinner(tint: .onInk) } else { Image(systemName: "arrow.right").font(.system(size: 16, weight: .semibold)) }
                    }
                    .foregroundStyle(Color.onInk)
                    .frame(width: 40, height: 40)
                    .background(Color.ink, in: Circle())
                    .padding(2)
                }
                .buttonStyle(.plain)
                .disabled(empty || isPosting)
                .opacity(empty ? 0.4 : 1)
                .accessibilityLabel("Post")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color.paper)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        .animation(.cwOut(CW.d2), value: composerFocused)
        .onAppear { if compose { composerFocused = true } }
    }

    // MARK: - Actions

    private func loadThread() async {
        defer { isLoading = false }
        if let full = try? await ThoughtService.thread(for: entry), !full.isEmpty {
            thread = full
        }
    }

    private func post() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let last = thread.last else { return }
        isPosting = true
        defer { isPosting = false }
        do {
            let created = try await ThoughtService.continueThread(after: last, content: text)
            draft = ""
            withAnimation(.snappy) { thread.append(created) }
            scrollToComposer = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch let e as APIError {
            postError = e.errorDescription
        } catch {
            postError = error.localizedDescription
        }
    }

    private func delete(_ target: DiaryEntry) async {
        do {
            let _: Empty = try await APIClient.shared.request(
                path: Endpoints.thought(username: target.username, thoughtId: target.id),
                method: .delete, requiresAuth: true
            )
            NotificationCenter.default.post(name: .diaryEntryDeleted, object: target.id)
            if target.id == root.id {
                dismiss()
            } else {
                withAnimation(.snappy) { thread.removeAll { $0.id == target.id } }
            }
        } catch let e as APIError {
            deleteError = e.errorDescription
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

// MARK: - The thought (06)

/// `th`: the book, stars and date, the words at 20/30, then Like · Repost ·
/// Share to story between two hairlines.
private struct RootThought: View {
    let entry: DiaryEntry
    let viewer: User
    let threadLabel: String?
    var onShare: () -> Void

    @StateObject private var toggles: ThoughtToggles

    init(entry: DiaryEntry, viewer: User, threadLabel: String?, onShare: @escaping () -> Void) {
        self.entry = entry
        self.viewer = viewer
        self.threadLabel = threadLabel
        self.onShare = onShare
        _toggles = StateObject(wrappedValue: ThoughtToggles(entry))
    }

    private var isOwn: Bool { viewer.username?.lowercased() == entry.username.lowercased() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isOwn { ThoughtHeader(entry: entry) }
            if let book = entry.book {
                NavigationLink(value: book.id) {
                    HStack(spacing: 10) {
                        BookCoverView(url: book.coverURL, width: CW.coverS, cornerRadius: CW.coverRadius)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(book.title).cw(.headline).foregroundStyle(Color.ink).lineLimit(2)
                            if !book.authorLine.isEmpty {
                                Text(book.authorLine).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if let t = entry.title, !t.isEmpty {
                Text(t).cw(.headline).foregroundStyle(Color.ink)
            }
            HStack {
                if let r = entry.rating, r > 0 {
                    StarRow(rating: Double(r), size: 14)
                        .accessibilityHidden(false)
                        .accessibilityLabel("\(r) out of 5 stars")
                }
                Spacer(minLength: 8)
                Text([threadLabel, ISO8601.parse(entry.createdAt)?.formatted(.dateTime.day().month(.abbreviated).year())]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.geistMono(13, relativeTo: .footnote))
                    .foregroundStyle(Color.muted)
            }
            Text(entry.plainText)
                .font(.geist(20, relativeTo: .title3))
                .tracking(-0.24)
                .lineSpacing(10)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            acts
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 8)
        .alert("Couldn't repost", isPresented: Binding(get: { toggles.error != nil }, set: { if !$0 { toggles.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(toggles.error ?? "")
        }
    }

    private var acts: some View {
        HStack(spacing: 18) {
            act(toggles.isLiked ? "heart.fill" : "heart",
                toggles.likesCount > 0 ? "\(toggles.likesCount)" : "Like",
                mono: toggles.likesCount > 0,
                label: toggles.isLiked ? "Unlike" : "Like") { Task { await toggles.toggleLike() } }
            act("arrow.2.squarepath",
                toggles.repostsCount > 0 ? "\(toggles.repostsCount)" : "Repost",
                mono: toggles.repostsCount > 0,
                on: toggles.isReposted,
                label: toggles.isReposted ? "Undo repost" : "Repost") { Task { await toggles.toggleRepost() } }
                .disabled(isOwn || entry.isPrivate)
                .opacity(isOwn || entry.isPrivate ? 0.35 : 1)
            act("square.and.arrow.up", "Share to story", label: "Share to story", action: onShare)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private func act(_ icon: String, _ text: String, mono: Bool = false, on: Bool = false, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).contentTransition(.symbolEffect(.replace))
                Text(text)
                    .font(mono ? .geistMono(14, relativeTo: .subheadline) : .geist(14, relativeTo: .subheadline))
                    .contentTransition(.numericText())
            }
            .font(.system(size: 15))
            .foregroundStyle(on ? Color.ink : Color.ink2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Follow-ups

/// A later post in the thread: its place ("2/3"), the words, and the small
/// action bar; delete or report from its own menu.
private struct ThreadItem: View {
    let entry: DiaryEntry
    let label: String
    let viewer: User
    var onShare: () -> Void
    var onDelete: () -> Void
    var onReport: () -> Void

    @StateObject private var toggles: ThoughtToggles

    init(entry: DiaryEntry, label: String, viewer: User,
         onShare: @escaping () -> Void, onDelete: @escaping () -> Void, onReport: @escaping () -> Void) {
        self.entry = entry
        self.label = label
        self.viewer = viewer
        self.onShare = onShare
        self.onDelete = onDelete
        self.onReport = onReport
        _toggles = StateObject(wrappedValue: ThoughtToggles(entry))
    }

    private var isOwn: Bool { viewer.username?.lowercased() == entry.username.lowercased() }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.geistMono(12, .medium, relativeTo: .caption)).foregroundStyle(Color.muted)
                Text(ThoughtFormat.relative(entry.createdAt)).cw(.footnote).foregroundStyle(Color.muted)
                Spacer()
                Menu {
                    if isOwn {
                        Button(role: .destructive, action: onDelete) { Label("Delete", systemImage: "trash") }
                    } else {
                        Button(action: onReport) { Label("Report", systemImage: "flag") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More")
            }
            Text(entry.plainText)
                .font(.geist(17, relativeTo: .body))
                .lineSpacing(7)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            ThoughtActionBar(entry: entry, isOwn: isOwn, toggles: toggles, onContinue: nil, onShare: onShare)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, CW.gutter) }
    }
}
