import SwiftUI

/// Reading status for the share flow: the card's running head.
enum ShareStatus: String, CaseIterable {
    case finished, reading, want, favourite

    var label: String {
        switch self {
        case .finished:  return "Just finished"
        case .reading:   return "Now reading"
        case .want:      return "Want to read"
        case .favourite: return "Favourite of 2026"
        }
    }
}

/// AppBook 10 `bp-card`: the status, the lifted cover, title, author · year,
/// the reader's rating in mono, and a footer of handle + mark, on a paper or
/// ink ground. Thoughts use the quote layout: the words set large, the book
/// underneath. Drawn in the board's units ×2.3 on a 450×800 story / 600×600
/// square canvas and rendered at 1080 px. Colours are fixed: a shared image
/// doesn't follow the scheme.
struct BookShareCardView: View {
    enum Format {
        case story, square

        /// Canvas for the thought card, which still draws at 540pt wide.
        var baseSize: CGSize {
            switch self {
            case .story:  return CGSize(width: 540, height: 960)
            case .square: return CGSize(width: 540, height: 540)
            }
        }

        /// scale → 1080px on the short edge.
        var renderScale: CGFloat { 1080.0 / baseSize.width }
    }

    enum Ground: String, CaseIterable { case paper, ink }

    /// Cover: the book as the object. Quote: the reader's line set large.
    enum Layout: String, CaseIterable { case cover, quote }

    /// The artboard for a format; render at `1080 / width`.
    static func canvas(_ format: Format) -> CGSize {
        format == .story ? CGSize(width: 450, height: 800) : CGSize(width: 600, height: 600)
    }

    let title: String
    let author: String
    let year: String?
    var coverImage: UIImage? = nil
    let handle: String?          // rendered as-is, e.g. "@hridyesh"
    let rating: Int?             // 0–5; nil or 0 hides the number
    let note: String?            // the quote layout's words
    let statusLabel: String      // e.g. "Just finished"; empty hides it
    var ground: Ground = .paper
    var layout: Layout = .cover
    let format: Format

    private var bg: Color { ground == .ink ? Color(rgb: 0x111110) : Color(rgb: 0xF6F6F4) }
    private var fg: Color { ground == .ink ? Color(rgb: 0xF6F6F4) : Color(rgb: 0x111110) }

    private var noteText: String? {
        guard let t = note?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t.count > 600 ? String(t.prefix(599)) + "…" : t
    }

    private var ratingValue: Int? {
        guard let rating, rating > 0 else { return nil }
        return min(rating, 5)
    }

    private var meta: String {
        guard let year, !year.isEmpty else { return author }
        return author.isEmpty ? year : "\(author) · \(year)"
    }

    /// Long lines step the type down so the card never clips.
    private var quoteSize: CGFloat {
        let n = noteText?.count ?? 0
        let base: CGFloat = n > 420 ? 17 : n > 300 ? 19 : n > 220 ? 22 : n > 140 ? 26 : n > 80 ? 30 : 36
        return format == .square ? base * 0.86 : base
    }

    var body: some View {
        let size = Self.canvas(format)
        Group {
            if layout == .quote, noteText != nil { quote }
            else if format == .square { square }
            else { story }
        }
        .padding(41)
        .frame(width: size.width, height: size.height)
        .background(bg)
        .foregroundStyle(fg)
        .environment(\.dynamicTypeSize, .large)
        .clipped()
    }

    // MARK: Layouts

    private var story: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 23) {
                status
                cover(width: 221)
                VStack(spacing: 12) {
                    Text(title)
                        .font(.geist(34, .semibold))
                        .tracking(-0.69)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                    if !meta.isEmpty { Text(meta).font(.geist(25)).opacity(0.75).lineLimit(2).multilineTextAlignment(.center) }
                }
                if let ratingValue { ratingText(ratingValue, size: 28) }
            }
            Spacer(minLength: 0)
            foot
        }
    }

    private var square: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 36) {
                cover(width: 200)
                VStack(alignment: .leading, spacing: 16) {
                    status
                    Text(title)
                        .font(.geist(36, .semibold))
                        .tracking(-0.72)
                        .lineLimit(4)
                        .minimumScaleFactor(0.6)
                    if !meta.isEmpty { Text(meta).font(.geist(22)).opacity(0.75).lineLimit(2) }
                    if let ratingValue { ratingText(ratingValue, size: 26) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            foot
        }
    }

    private var quote: some View {
        VStack(alignment: .leading, spacing: 0) {
            status
            Spacer(minLength: 24)
            Text("“\(noteText ?? "")”")
                .font(.geist(quoteSize, .medium))
                .tracking(-0.02 * quoteSize)
                .lineSpacing(quoteSize * 0.22)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 24)
            if !title.isEmpty {
                HStack(alignment: .center, spacing: 18) {
                    cover(width: format == .square ? 64 : 78)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.geist(24, .semibold)).tracking(-0.48).lineLimit(2)
                        if !meta.isEmpty { Text(meta).font(.geist(18)).opacity(0.75).lineLimit(1) }
                    }
                }
                .padding(.bottom, 28)
            }
            foot
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pieces

    @ViewBuilder
    private var status: some View {
        if !statusLabel.isEmpty {
            Text(statusLabel.uppercased())
                .font(.geistMono(20, .semibold))
                .tracking(2.9)
                .opacity(0.7)
        }
    }

    private func ratingText(_ r: Int, size: CGFloat) -> some View {
        Text(String(format: "%.1f / 5", Double(r)))
            .font(.geistMono(size, .semibold))
            .monospacedDigit()
    }

    private var foot: some View {
        HStack {
            if let handle, !handle.isEmpty {
                Text(handle).font(.geistMono(21, .medium)).lineLimit(1)
            }
            Spacer(minLength: 12)
            Wordmark(size: 34, showsName: false, color: fg)
        }
        .opacity(0.7)
    }

    /// The real cover when it loaded; the typeset fallback otherwise (drawn
    /// synchronously, which the renderer needs).
    private func cover(width w: CGFloat) -> some View {
        Group {
            if let coverImage {
                Image(uiImage: coverImage).resizable().scaledToFill()
                    .frame(width: w, height: w * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: w * 0.02, style: .continuous))
            } else {
                BookCoverView(url: nil, width: w, cornerRadius: 0, title: title, author: author)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 36)
    }
}
