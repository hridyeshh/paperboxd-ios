import SwiftUI

/// AppBook 08: Finished, set as a diary entry (the finish day, and the month
/// with the days you read it raised); stars pop as you tap, a note is
/// optional; Done saves the rating and note as your review.
struct FinishSheet: View {
    @ObservedObject var viewModel: BookDetailViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rating = 0
    @State private var note = ""
    @State private var shown = false
    @FocusState private var noteFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                diary
                    .padding(.top, 20)
                    .padding(.bottom, 8)

                Text("You finished \(viewModel.book?.title ?? "it").").cw(.title2).foregroundStyle(Color.ink)
                Text("What did you think? Your followers will see that you finished it.")
                    .cw(.callout).foregroundStyle(Color.ink2)

                StarPicker(rating: $rating).padding(.top, 4)
                Text(rating > 0 ? "\(rating) star\(rating == 1 ? "" : "s")" : "Tap to rate").cw(.label).foregroundStyle(Color.muted)

                TextField("Add a note", text: $note, axis: .vertical)
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1...5)
                    .focused($noteFocused)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .background(Color.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(noteFocused ? Color.ink : Color.line2, lineWidth: noteFocused ? 1.5 : 1))
                    .padding(.top, 6)

                Button("Done", action: done)
                    .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true, loading: viewModel.isSubmittingReview))
                    .disabled(viewModel.isSubmittingReview)
                    .padding(.top, 4)

                Text("+25 XP · Finish a book") // XPBookRead in xp_service.go
                    .font(.geistMono(12, .medium, relativeTo: .caption))
                    .tracking(0.48)
                    .foregroundStyle(Color.muted)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            rating = viewModel.myReview?.rating ?? 0
            note = viewModel.myReview?.review ?? ""
            shown = true
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    /// Board "A diary entry" (2026-11-28): the cover with nothing on it, the
    /// finish day large, the month as one tick a day (`FinishSpan`).
    private var diary: some View {
        let now = Date.now
        let start = BookDates.parse(viewModel.progress?.startedAt)
        let span = FinishSpan(start: start, finish: now)
        let meta = meta(span, start: start, finish: now)
        return HStack(alignment: .bottom, spacing: 18) {
            BookCoverView(url: viewModel.book?.coverURL, width: 120, cornerRadius: 0,
                          title: viewModel.book?.title ?? "", author: viewModel.book?.authorLine)
            VStack(alignment: .leading, spacing: 8) {
                Text("\(span.finishDay)")
                    .font(.geist(76, .black, relativeTo: .largeTitle)).tracking(-4.5).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text("\(now.formatted(.dateTime.month(.abbreviated))) · \(now.formatted(.dateTime.weekday(.wide)))")
                    .font(.geistMono(12, .semibold, relativeTo: .caption)).tracking(1.7).textCase(.uppercase)
                    .foregroundStyle(Color.muted)
                ticks(span).padding(.top, 2)
                if let meta {
                    Text(meta)
                        .font(.geistMono(12, .medium, relativeTo: .caption)).tracking(0.5).textCase(.uppercase)
                        .foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Finished \(now.formatted(date: .complete, time: .omitted))", meta].compactMap { $0 }.joined(separator: ". "))
    }

    /// The finish day's month, one tick a day: the days you were reading raised in ink, the finish day in ember.
    private func ticks(_ span: FinishSpan) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...span.daysInMonth, id: \.self) { d in
                let end = d == span.finishDay, read = d >= span.firstDay && d < span.finishDay
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(end ? Color.ember : read ? Color.ink : Color.surface2)
                    .frame(maxWidth: .infinity)
                    .frame(height: end ? 26 : read ? 18 : 8)
                    .scaleEffect(y: shown || reduceMotion || !(end || read) ? 1 : 0.2, anchor: .bottom)
                    .animation(reduceMotion ? nil : .cwOut(0.5).delay(0.25 + Double(d - span.firstDay) * 0.022), value: shown)
            }
        }
        .frame(height: 26, alignment: .bottom)
    }

    /// "3–28 Nov · 25 days · 152 pages": the dates only with a start date, the pages only with a count.
    private func meta(_ span: FinishSpan, start: Date?, finish: Date) -> String? {
        var parts: [String] = []
        if let start, let days = span.days {
            let from = min(start, finish)
            let style: Date.IntervalFormatStyle = Calendar.current.isDate(from, equalTo: finish, toGranularity: .year)
                ? .interval.day().month(.abbreviated) : .interval.day().month(.abbreviated).year()
            parts.append((from..<finish).formatted(style))
            parts.append("\(days) \(days == 1 ? "day" : "days")")
        }
        if let pages = viewModel.book?.pageCount { parts.append("\(pages) pages") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func done() {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let mine = viewModel.myReview
        guard rating != (mine?.rating ?? 0) || text != (mine?.review ?? "") else { dismiss(); return }
        Task {
            if await viewModel.submitReview(rating: rating, review: text.isEmpty ? nil : text) { dismiss() }
        }
    }
}
