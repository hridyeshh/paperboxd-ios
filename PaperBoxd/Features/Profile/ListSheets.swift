import SwiftUI

// AppLists 01 and 03, plus the empty list's Add books search.

// MARK: - Service

enum ListService {
    static func ownLists(_ username: String) async throws -> [ReadingList] {
        let resp: UserListsResponse = try await APIClient.shared.request(
            path: Endpoints.userLists(username: username), method: .get, requiresAuth: true)
        return resp.ownLists
    }

    static func detail(_ username: String, _ listId: String) async throws -> ListDetailResponse {
        try await APIClient.shared.request(
            path: Endpoints.listDetail(username: username, listId: listId), method: .get, requiresAuth: true)
    }

    static func create(_ username: String, title: String, description: String?, isPrivate: Bool) async throws -> ReadingList {
        struct Body: Encodable {
            let title: String
            let description: String?
            let isPrivate: Bool
            enum CodingKeys: String, CodingKey { case title, description; case isPrivate = "is_private" }
        }
        return try await APIClient.shared.request(
            path: Endpoints.userLists(username: username), method: .post,
            body: Body(title: title, description: description, isPrivate: isPrivate), requiresAuth: true)
    }

    /// Adds by Paperboxd id, or by Google id for a search hit that isn't
    /// stored yet. "Already in list" (409) counts as done.
    static func add(_ book: Book, username: String, listId: String) async throws {
        struct Body: Encodable {
            let bookID: String?
            let googleBooksID: String?
            enum CodingKeys: String, CodingKey { case bookID = "book_id"; case googleBooksID = "google_books_id" }
        }
        let body = UUID(uuidString: book.id) != nil
            ? Body(bookID: book.id, googleBooksID: nil)
            : Body(bookID: nil, googleBooksID: book.googleBooksId ?? book.id)
        do {
            let _: Empty = try await APIClient.shared.request(
                path: Endpoints.listBooks(username: username, listId: listId), method: .post, body: body, requiresAuth: true)
        } catch let e as APIError {
            guard case .validation(let message) = e, message.lowercased().contains("already") else { throw e }
        }
    }

    static func remove(_ bookId: String, username: String, listId: String) async throws {
        let _: Empty = try await APIClient.shared.request(
            path: Endpoints.listBook(username: username, listId: listId, bookId: bookId), method: .delete, requiresAuth: true)
    }
}

// MARK: - Pieces

/// A list's first four covers on surface-2.
struct ListCollage: View {
    let urls: [String]
    var radius: CGFloat = 14
    var inset: CGFloat = 10
    var spacing: CGFloat = 6

    var body: some View {
        Color.surface2
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: 2), spacing: spacing) {
                    ForEach(Array(urls.prefix(4).enumerated()), id: \.offset) { _, url in
                        GridCoverCell(url: url)
                    }
                }
                .padding(inset)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// `a-check` / `a-radio`: a 24 pt circle, ink with a tick when on.
struct CheckCircle: View {
    let isOn: Bool
    var radio = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(isOn ? Color.ink : Color.line2, lineWidth: 1.5)
            if isOn {
                if radio {
                    Circle().fill(Color.ink).padding(6)
                } else {
                    Circle().fill(Color.ink)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.onInk)
                }
            }
        }
        .frame(width: 24, height: 24)
        .animation(.cwOut(CW.d1), value: isOn)
        .accessibilityHidden(true)
    }
}

// MARK: - 01 New list

struct CreateListSheet: View {
    let username: String
    /// Called with the new list before the sheet closes.
    let onCreated: (ReadingList) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var description = ""
    @State private var isPrivate = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private enum Field { case name, description }

    private var canSave: Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && t.count <= 50 && description.count <= 200
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
                Spacer()
                Text("New list").cw(.headline).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Create list") { Task { await save() } }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm, loading: isSaving))
                    .disabled(!canSave || isSaving)
                    .accessibilityLabel(isSaving ? "Creating…" : "Create list")
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 14)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CWField(label: "Name", isFocused: focus == .name) {
                        counter(title.count, 50)
                    } box: {
                        TextField("", text: $title, prompt: fieldPrompt("Books that ruined me"))
                            .focused($focus, equals: .name)
                            .submitLabel(.next)
                            .onSubmit { focus = .description }
                    }
                    CWField(label: "Description", isFocused: focus == .description) {
                        if description.isEmpty {
                            Text("Optional").cw(.footnote).foregroundStyle(Color.muted)
                        } else {
                            counter(description.count, 200)
                        }
                    } box: {
                        TextField("", text: $description, prompt: fieldPrompt("What are you collecting?"), axis: .vertical)
                            .lineLimit(3...6)
                            .focused($focus, equals: .description)
                            .padding(.vertical, 14)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Who can see it").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
                        privacyOption(false, "List", "Anyone can see this list on your profile.")
                        privacyOption(true, "Private list", "Only you, and anyone you grant access.")
                    }

                    if let errorMessage {
                        Text(errorMessage).cw(.footnote).foregroundStyle(Color.danger)
                    }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .interactiveDismissDisabled(isSaving)
        .onAppear { focus = .name }
    }

    /// Mono count, shown once you start typing; danger past the limit.
    @ViewBuilder
    private func counter(_ n: Int, _ max: Int) -> some View {
        if n > 0 {
            Text("\(n)/\(max)")
                .font(.geistMono(12, .medium, relativeTo: .caption))
                .monospacedDigit()
                .foregroundStyle(n > max ? Color.danger : Color.muted)
        }
    }

    private func privacyOption(_ value: Bool, _ title: String, _ sub: String) -> some View {
        let on = isPrivate == value
        return Button { isPrivate = value } label: {
            HStack(spacing: 14) {
                CheckCircle(isOn: on, radio: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).cw(.headline).foregroundStyle(Color.ink)
                    Text(sub).cw(.footnote).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(on ? Color.ink : Color.line2, lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let d = description.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let created = try await ListService.create(username, title: t, description: d.isEmpty ? nil : d, isPrivate: isPrivate)
            onCreated(created)
            dismiss()
        } catch {
            errorMessage = "Couldn't create the list. Try again."
        }
        isSaving = false
    }
}

// MARK: - 03 Add to list

/// Every list you own, ticked where the book already is; a tap adds or
/// removes at once. New list makes one and drops the book in.
struct AddToListSheet: View {
    let book: Book
    let username: String
    @Environment(\.dismiss) private var dismiss

    @State private var lists: [ReadingList] = []
    @State private var holding: Set<String> = []
    @State private var heldAtOpen: Set<String> = []
    @State private var busy: Set<String> = []
    @State private var isLoading = true
    @State private var failed = false
    @State private var showCreate = false
    @State private var toast: String?
    @State private var addedTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BookSheetHeader(title: "Add to list", done: "Done") { dismiss() }
            HStack(spacing: 12) {
                BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius)
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title).cw(.headline).foregroundStyle(Color.ink).lineLimit(1)
                    if !book.authorLine.isEmpty { Text(book.authorLine).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1) }
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.bottom, 6)
            .accessibilityElement(children: .combine)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading {
                        PBSpinner().frame(maxWidth: .infinity).padding(.vertical, 24)
                    } else if failed {
                        CalmState(.error { Task { await load() } }).padding(CW.gutter)
                    } else {
                        ForEach(lists) { listRow($0) }
                    }
                    newListRow
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .cwToast($toast)
        .sensoryFeedback(.success, trigger: addedTick)
        .task { if isLoading { await load() } }
        .sheet(isPresented: $showCreate) {
            CreateListSheet(username: username) { created in
                Task { await addToNew(created) }
            }
        }
    }

    private func listRow(_ list: ReadingList) -> some View {
        let on = holding.contains(list.id)
        let count = list.bookCount + (on ? 1 : 0) - (heldAtOpen.contains(list.id) ? 1 : 0)
        let meta = [list.isPrivate ? "Private" : nil, "\(count) \(count == 1 ? "book" : "books")",
                    heldAtOpen.contains(list.id) && on ? "already here" : nil].compactMap { $0 }.joined(separator: " · ")
        return Button { Task { await toggle(list) } } label: {
            HStack(spacing: 14) {
                ListCollage(urls: list.coverURLs, radius: 10, inset: 6, spacing: 3).frame(width: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.title).cw(.headline).foregroundStyle(Color.ink).lineLimit(1)
                    Text(meta).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                CheckCircle(isOn: on)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 6)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy.contains(list.id))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private var newListRow: some View {
        Button { showCreate = true } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .frame(width: 64, height: 48)
                    .overlay(Image(systemName: "plus").font(.system(size: 16)).foregroundStyle(Color.muted))
                Text("New list").cw(.headline).foregroundStyle(Color.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 6)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        isLoading = true
        failed = false
        do {
            let own = try await ListService.ownLists(username)
            let bookId = book.id
            // ponytail: one detail call per list to draw the ticks; add a
            // contains=bookId flag to GET lists if readers keep many lists.
            let held = await withTaskGroup(of: String?.self) { group in
                for list in own {
                    group.addTask {
                        let d = try? await ListService.detail(username, list.id)
                        return d?.books.contains { $0.id == bookId } == true ? list.id : nil
                    }
                }
                var ids = Set<String>()
                for await id in group { if let id { ids.insert(id) } }
                return ids
            }
            lists = own
            holding = held
            heldAtOpen = held
        } catch {
            failed = true
        }
        isLoading = false
    }

    private func toggle(_ list: ReadingList) async {
        guard !busy.contains(list.id) else { return }
        busy.insert(list.id)
        defer { busy.remove(list.id) }
        let adding = !holding.contains(list.id)
        withAnimation(.cwOut(CW.d1)) { setHolding(list.id, adding) }
        do {
            if adding {
                try await ListService.add(book, username: username, listId: list.id)
                addedTick += 1
                toast = "Added to \(list.title)"
            } else {
                try await ListService.remove(book.id, username: username, listId: list.id)
                toast = "Removed from \(list.title)"
            }
        } catch {
            withAnimation(.cwOut(CW.d1)) { setHolding(list.id, !adding) }
            toast = "Couldn't update \(list.title). Try again."
        }
    }

    private func setHolding(_ id: String, _ on: Bool) {
        if on { holding.insert(id) } else { holding.remove(id) }
    }

    private func addToNew(_ list: ReadingList) async {
        lists.insert(list, at: 0)
        await toggle(list)
    }
}

// MARK: - Add books (the empty list's way forward)

/// Search, then add in place; the list reloads when the sheet closes.
struct AddBooksSheet: View {
    let username: String
    let listId: String
    let existing: Set<String>
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [Book] = []
    @State private var isSearching = false
    @State private var added: Set<String> = []
    @State private var busy: Set<String> = []
    @State private var toast: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BookSheetHeader(title: "Add books", done: "Done") { dismiss() }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                TextField("", text: $query, prompt: fieldPrompt("Search books..."))
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .tint(Color.ink)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($focused)
                if isSearching { PBSpinner() }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.surface2, in: Capsule())
            .padding(.horizontal, CW.gutter)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(results) { row($0) }
                    if results.isEmpty && !isSearching && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("No books found").cw(.callout).foregroundStyle(Color.muted).padding(.top, 32)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .cwToast($toast)
        .sensoryFeedback(.success, trigger: added.count)
        .onAppear { focused = true }
        .task(id: query) { await search() }
    }

    private func row(_ book: Book) -> some View {
        let isIn = added.contains(book.id) || existing.contains(book.id)
        return HStack(spacing: 12) {
            BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(1)
                if !book.authorLine.isEmpty { Text(book.authorLine).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Button { Task { await add(book) } } label: {
                Group {
                    if busy.contains(book.id) { PBSpinner() } else { CheckCircle(isOn: isIn).overlay { if !isIn { Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ink) } } }
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(isIn || busy.contains(book.id))
            .accessibilityLabel(isIn ? "In this list" : "Add \(book.title)")
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 6)
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { results = []; return }
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled else { return }
        isSearching = true
        defer { isSearching = false }
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        let resp: BookListResponse? = try? await APIClient.shared.request(
            path: Endpoints.searchBooks + "?q=\(encoded)&page_size=12", method: .get, requiresAuth: false)
        guard !Task.isCancelled else { return }
        results = resp?.items ?? []
    }

    private func add(_ book: Book) async {
        busy.insert(book.id)
        defer { busy.remove(book.id) }
        do {
            try await ListService.add(book, username: username, listId: listId)
            added.insert(book.id)
        } catch {
            toast = "Couldn't add \(book.title). Try again."
        }
    }
}
