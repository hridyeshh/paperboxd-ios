import SwiftUI

/// A book result: cover, title, author · year, average in mono, and + TBR in
/// place. Added keeps the row and turns the button soft.
struct BookSearchResultRow: View {
    let book: Book
    var added = false
    var onAdd: () -> Void = { }

    var body: some View {
        HStack(spacing: 14) {
            BookCoverView(url: book.coverURL, width: CW.coverS, cornerRadius: 3, title: book.title, author: book.authorLine)

            VStack(alignment: .leading, spacing: 3) {
                Text(book.title)
                    .font(.geist(16, .semibold, relativeTo: .body))
                    .tracking(-0.16)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                if !authorYearLine.isEmpty {
                    Text(authorYearLine).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                }
                if let rating = book.averageRating {
                    Text(String(format: "★ %.1f", rating))
                        .font(.geistMono(13, relativeTo: .footnote))
                        .monospacedDigit()
                        .foregroundStyle(Color.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onAdd) {
                HStack(spacing: 4) {
                    Image(systemName: added ? "checkmark" : "plus").font(.system(size: 12, weight: .semibold))
                    Text(added ? "Added" : "TBR")
                }
            }
            .buttonStyle(CWButtonStyle(kind: added ? .soft : .line, size: .sm))
            .disabled(added)
            .accessibilityLabel(added ? "Added to TBR" : "Add to TBR")
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var authorYearLine: String {
        var parts: [String] = []
        if !book.authors.isEmpty { parts.append(book.authorLine) }
        if let year = book.publishedYear { parts.append(year) }
        return parts.joined(separator: " · ")
    }
}
