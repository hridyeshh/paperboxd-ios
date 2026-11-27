import SwiftUI

// MARK: - Reading now (profile)

/// The profile's reading-now card (AppProfile 01/07, `pr-now`): a 40 pt cover,
/// the title with a mono label, an ink bar and "p. 212 of 303".
/// Data: GET /reading/last.
struct LastLoggedBookCard: View {
    let book: LastLoggedBook
    var label: String = "Reading now"

    var body: some View {
        HStack(spacing: 12) {
            BookCoverView(url: book.coverURL, width: 40, cornerRadius: CW.coverRadius, title: book.title, author: book.author)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(book.title)
                        .font(.geist(13, .semibold, relativeTo: .footnote))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(label).cw(.label).foregroundStyle(Color.muted).lineLimit(1)
                }
                if book.totalPages > 0 {
                    ProgressView(value: Double(book.displayPercent), total: 100)
                        .tint(Color.ink)
                }
                Text(book.totalPages > 0 ? "p. \(book.currentPage) of \(book.totalPages)" : "p. \(book.currentPage)")
                    .font(.geistMono(13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
