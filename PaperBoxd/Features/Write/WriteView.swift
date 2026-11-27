import SwiftUI

/// AppWrite 01–04: a quiet page with the keyboard already up. Cancel and an
/// ink Post on top, the attached book, the text in Geist 19/28, and a tool
/// row riding the keyboard: stars, the reading date, the character count.
struct WriteView: View {
    @StateObject private var vm: WriteViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showDiscard = false
    @State private var showAttach = false
    @State private var showDatePicker = false
    @FocusState private var textFocused: Bool

    init(username: String, preselectedBook: Book? = nil) {
        _vm = StateObject(wrappedValue: WriteViewModel(preselectedBook: preselectedBook, username: username))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            bookRow
            editor
        }
        .background(Color.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { tools }
        .onAppear { textFocused = true }
        .onChange(of: vm.didSubmit) { _, submitted in
            if submitted { dismiss() }
        }
        .sheet(isPresented: $showAttach, onDismiss: { textFocused = true }) {
            AttachBookSheet(vm: vm)
        }
        .alert("Discard entry?", isPresented: $showDiscard) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) { }
        } message: {
            Text("Your entry will not be saved.")
        }
    }

    // MARK: - Bar

    private var topBar: some View {
        HStack {
            Button("Cancel", action: handleCancel)
                .buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
            Spacer()
            Button("Post") { Task { await vm.submit() } }
                .buttonStyle(CWButtonStyle(kind: .ink, size: .sm, loading: vm.isLoading))
                .disabled(!vm.canSubmit)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    // MARK: - Book

    @ViewBuilder
    private var bookRow: some View {
        if let book = vm.selectedBook {
            HStack(spacing: 12) {
                BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius, title: book.title, author: book.authorLine)
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title).cw(.headline).foregroundStyle(Color.ink).lineLimit(2)
                    let meta = [book.authorLine, vm.selectedPage.map { "p. \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }
                    if !meta.isEmpty {
                        Text(meta.joined(separator: " · ")).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    vm.selectedBook = nil
                    vm.selectedPage = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove book")
            }
            .padding(.leading, 12)
            .padding(.vertical, 6)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
            .padding(.horizontal, CW.gutter)
            .padding(.top, 6)
        } else {
            Button { showAttach = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                    Text("Attach a book").cw(.callout)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color.muted)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.line2, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 6)
        }
    }

    // MARK: - Text

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $vm.content)
                .font(.geist(19, relativeTo: .title3))
                .tracking(-0.19)
                .lineSpacing(9)
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .scrollContentBackground(.hidden)
                .focused($textFocused)
                // TextEditor insets its text by 5 pt; pull back to the gutter.
                .padding(.horizontal, CW.gutter - 5)
            if vm.content.isEmpty {
                Text("What are you reading?")
                    .font(.geist(19, relativeTo: .title3))
                    .foregroundStyle(Color.muted)
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 12)
        .overlay(alignment: .bottomLeading) {
            if let err = vm.errorMessage {
                Text(err).cw(.footnote).foregroundStyle(Color.danger)
                    .padding(.horizontal, CW.gutter).padding(.bottom, 8)
            }
        }
    }

    // MARK: - Tools (rides the keyboard)

    private var ratingBinding: Binding<Int> {
        // Tapping the current star again clears the rating.
        Binding(get: { vm.rating ?? 0 }, set: { vm.rating = $0 == vm.rating ? nil : $0 })
    }

    private var tools: some View {
        HStack(spacing: 8) {
            // 22 pt (30 pt frames) so stars, the date chip and the count fit 393 pt without wrapping "Today".
            StarPicker(rating: ratingBinding, size: 22)
            Spacer(minLength: 4)
            Button { showDatePicker = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar").font(.system(size: 13, weight: .medium))
                    Text(dateLabel)
                }
                .fixedSize()
                .font(.geist(14, .medium, relativeTo: .subheadline))
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Color.surface2, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reading date, \(dateLabel)")
            .popover(isPresented: $showDatePicker) {
                DatePicker("Reading date", selection: $vm.readingDate, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Color.ink)
                    // A popover sizes to the calendar's ideal width, which collapses to a strip.
                    .frame(width: 320)
                    .padding()
                    .presentationCompactAdaptation(.popover)
            }
            Text("\(vm.charCount) chars")
                .font(.geistMono(13, relativeTo: .footnote))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color.muted)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Color.paper)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private var dateLabel: String {
        Calendar.current.isDateInToday(vm.readingDate)
            ? "Today"
            : vm.readingDate.formatted(.dateTime.day().month(.abbreviated))
    }

    private func handleCancel() {
        if vm.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            dismiss()
        } else {
            showDiscard = true
        }
    }
}

// MARK: - 03 Attach a book

/// What you're reading first, then search (debounced). Picking one fills the
/// book row and returns to the text.
private struct AttachBookSheet: View {
    @ObservedObject var vm: WriteViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BookSheetHeader(title: "Attach a book") { dismiss() }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                TextField("", text: $vm.bookSearchQuery, prompt: fieldPrompt("Search books..."))
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .tint(Color.ink)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searchFocused)
                    .onChange(of: vm.bookSearchQuery) { vm.onSearchChange() }
                if vm.isSearchingBooks { PBSpinner() }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.surface2, in: Capsule())
            .padding(.horizontal, CW.gutter)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if vm.bookSearchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        if !vm.readingNow.isEmpty {
                            label("Reading now")
                            ForEach(vm.readingNow) { item in
                                row(item.book, meta: item.currentPage.map { "\(item.book.authorLine) · p. \($0)" }) {
                                    pick(item.book, page: item.currentPage)
                                }
                            }
                        }
                    } else if vm.bookSearchResults.isEmpty && !vm.isSearchingBooks {
                        Text("No books found").cw(.callout).foregroundStyle(Color.muted)
                            .frame(maxWidth: .infinity).padding(.top, 32)
                    } else {
                        ForEach(vm.bookSearchResults) { book in
                            row(book, meta: nil) { pick(book, page: nil) }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .task { await vm.loadReadingNow() }
    }

    private func label(_ text: String) -> some View {
        Text(text).cw(.label).foregroundStyle(Color.muted)
            .padding(.horizontal, CW.gutter).padding(.top, 10).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ book: Book, meta: String?, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 12) {
                BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius, title: book.title, author: book.authorLine)
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title).font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(1)
                    let sub = meta ?? book.authorLine
                    if !sub.isEmpty { Text(sub).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ book: Book, page: Int?) {
        vm.selectedBook = book
        vm.selectedPage = page
        vm.bookSearchQuery = ""
        vm.bookSearchResults = []
        dismiss()
    }
}
