import SwiftUI

// AppBook band 2: the native sheets the action row opens.

/// A sheet's title row: title3 on the left, a round close or a soft Done.
struct BookSheetHeader: View {
    let title: String
    var done: String? = nil
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title).cw(.title3).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Spacer()
            if let done {
                Button(done, action: close).buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
            } else {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
        }
        .padding(.leading, CW.gutter)
        .padding(.trailing, done == nil ? 8 : CW.gutter)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}

// MARK: - 06 Shelve

struct ShelveSheet: View {
    let current: BookDetailViewModel.LibraryShelf?
    let onSelect: (BookDetailViewModel.LibraryShelf?) -> Void
    /// AppLists 03: opens Add to list in place of this sheet.
    var onAddToList: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    private let options: [(BookDetailViewModel.LibraryShelf, String, String, String)] = [
        (.tbr, "bookmark", "Add to TBR", "To-be-read — your want-to-read queue"),
        (.bookshelf, "book", "Add to Bookshelf", "Books you own — lands on your bookshelf"),
        (.read, "checkmark", "Mark as Read", "Finished — 100% progress on your bookshelf"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BookSheetHeader(title: "Add to library") { dismiss() }
            ForEach(options.indices, id: \.self) { i in
                let (shelf, icon, title, sub) = options[i]
                row(icon: icon, title: title, sub: sub, on: current == shelf) {
                    if current == shelf { dismiss() } else { onSelect(shelf) }
                }
            }
            if let onAddToList {
                row(icon: "text.badge.plus", title: "Add to a list", sub: nil, on: false, run: onAddToList)
            }
            if current != nil {
                Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, CW.gutter).padding(.vertical, 6)
                row(icon: "minus", title: "Remove from library", sub: nil, on: false, danger: true) { onSelect(nil) }
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    private func row(icon: String, title: String, sub: String?, on: Bool, danger: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(danger ? Color.danger : Color.ink)
                    .frame(width: 44, height: 44)
                    .background(Color.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.geist(16, .semibold, relativeTo: .body))
                        .foregroundStyle(danger ? Color.danger : Color.ink)
                    if let sub { Text(sub).cw(.footnote).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 8)
                if on {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ink)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 8)
            .frame(minHeight: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Rate

/// Tap-to-set stars that pop as they fill; used by Rate and Finished.
struct StarPicker: View {
    @Binding var rating: Int
    var size: CGFloat = 36

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { n in
                Button { rating = n } label: {
                    Image(systemName: "star.fill")
                        .font(.system(size: size * 0.86))
                        .foregroundStyle(n <= rating ? Color.ink : Color.surface3)
                        .symbolEffect(.bounce, value: n <= rating ? rating : 0)
                        .frame(width: size + 8, height: size + 8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(n) star\(n == 1 ? "" : "s")")
                .accessibilityAddTraits(n == rating ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: rating)
    }
}

struct RateSheet: View {
    let isSubmitting: Bool
    let canDelete: Bool
    let onSave: (Int) -> Void
    let onDelete: () -> Void
    @State private var rating: Int
    @Environment(\.dismiss) private var dismiss

    init(initial: Int, isSubmitting: Bool, canDelete: Bool, onSave: @escaping (Int) -> Void, onDelete: @escaping () -> Void) {
        self.isSubmitting = isSubmitting
        self.canDelete = canDelete
        self.onSave = onSave
        self.onDelete = onDelete
        _rating = State(initialValue: initial)
    }

    var body: some View {
        VStack(spacing: 12) {
            BookSheetHeader(title: "Your rating") { dismiss() }
            StarPicker(rating: $rating)
            Text(rating > 0 ? "\(rating) star\(rating == 1 ? "" : "s")" : "Tap to rate").cw(.label).foregroundStyle(Color.muted)
            Button("Save") { onSave(rating) }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true, loading: isSubmitting))
                .disabled(rating == 0 || isSubmitting)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
            if canDelete {
                Button("Remove rating & review", role: .destructive, action: onDelete)
                    .font(.geist(14, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Color.danger)
                    .frame(minHeight: 44)
                    .disabled(isSubmitting)
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.height(canDelete ? 330 : 286)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }
}

// MARK: - Review

struct ReviewSheet: View {
    let isSubmitting: Bool
    let canDelete: Bool
    let onPost: (String) -> Void
    let onDelete: () -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(initial: String, isSubmitting: Bool, canDelete: Bool, onPost: @escaping (String) -> Void, onDelete: @escaping () -> Void) {
        self.isSubmitting = isSubmitting
        self.canDelete = canDelete
        self.onPost = onPost
        self.onDelete = onDelete
        _text = State(initialValue: initial)
    }

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BookSheetHeader(title: "Review") { dismiss() }
            TextField("What stayed with you? Half-formed thoughts welcome…", text: $text, axis: .vertical)
                .font(.geist(16, relativeTo: .body))
                .foregroundStyle(Color.ink)
                .lineLimit(4...12)
                .focused($focused)
                .padding(14)
                .background(Color.paper, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
                    .strokeBorder(focused ? Color.ink : Color.line2, lineWidth: focused ? 1.5 : 1))
                .padding(.horizontal, CW.gutter)
            Button("Post review") { onPost(text) }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true, loading: isSubmitting))
                .disabled(empty || isSubmitting)
                .padding(.horizontal, CW.gutter)
            if canDelete {
                Button("Remove rating & review", role: .destructive, action: onDelete)
                    .font(.geist(14, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Color.danger)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(isSubmitting)
            }
            Spacer(minLength: 0)
        }
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }
}

// MARK: - 09 Log pages

struct LogPagesSheet: View {
    let finishLine: String?
    let onSave: (Int, Int) -> Void
    @State private var text: String
    @State private var total: Int
    @State private var showTotal = false
    @State private var totalText = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    private let start: Int
    private let startTotal: Int

    init(page: Int, total: Int, finishLine: String?, onSave: @escaping (Int, Int) -> Void) {
        self.finishLine = finishLine
        self.onSave = onSave
        start = page
        startTotal = total
        _text = State(initialValue: "\(page)")
        _total = State(initialValue: total)
    }

    private var page: Int { min(Int(text) ?? 0, total > 0 ? total : Int.max) }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Reading progress").cw(.label).foregroundStyle(Color.muted)
                Spacer()
                Button("Done", action: done).buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 14)

            HStack(spacing: 10) {
                PageStepButton(delta: -1, label: "One page back", step: step)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", text: $text)
                        .keyboardType(.numberPad)
                        .focused($focused)
                        .font(.geistMono(40, .semibold, relativeTo: .largeTitle))
                        .tracking(-1.6)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                        .accessibilityLabel("Current page")
                    if total > 0 {
                        Text("/ \(total)").font(.geistMono(16, .medium, relativeTo: .callout)).foregroundStyle(Color.muted)
                    }
                }
                .foregroundStyle(Color.ink)
                .padding(.vertical, 10)
                .padding(.horizontal, 18)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ink, lineWidth: 1.5))
                .onTapGesture { focused = true }
                PageStepButton(delta: 1, label: "One page forward", step: step)
            }
            .padding(.vertical, 8)

            HStack(spacing: 4) {
                Text("Tap ± for one page · hold for ten ·")
                Button("Set total") { totalText = total > 0 ? "\(total)" : ""; showTotal = true }
                    .underline()
                    .foregroundStyle(Color.ink)
            }
            .cw(.footnote)
            .foregroundStyle(Color.muted)
            if let finishLine { Text(finishLine).cw(.footnote).foregroundStyle(Color.ink).padding(.top, 2) }
            Spacer(minLength: 0)
        }
        .onAppear { focused = true }
        .onChange(of: text) { _, new in
            let digits = new.filter(\.isNumber)
            if digits != new { text = digits }
        }
        .alert("Set total pages", isPresented: $showTotal) {
            TextField("Pages", text: $totalText).keyboardType(.numberPad)
            Button("Cancel", role: .cancel) {}
            Button("Save") { if let n = Int(totalText), n > 0 { total = n } }
        } message: {
            Text("Fix the page count if this edition differs.")
        }
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    private func step(_ delta: Int) {
        text = "\(max(0, min(page + delta, total > 0 ? total : Int.max)))"
    }

    private func done() {
        if page != start || total != startTotal { onSave(page, total > 0 ? total : max(page, 1)) }
        dismiss()
    }
}
