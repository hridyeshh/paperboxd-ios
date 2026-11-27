import SwiftUI

/// The Foundations cover: 2:3, 3 pt corners, spine sheen, sh-1 (sh-2 when
/// `lifted`). A missing or broken image gets the typeset fallback, tinted by
/// the title exactly as on the web, so a wall never has a hole.
/// Never pass `.infinity` as width — use GridCoverCell or GeometryReader at the call site.
struct BookCoverView: View {
    let url: String?
    let width: CGFloat
    // ponytail: kept so callers compile; covers are always CW.coverRadius now.
    // Screen phases drop the argument as they rebuild each call site.
    let cornerRadius: CGFloat
    var title: String = ""
    var author: String? = nil
    var lifted: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var w: CGFloat { max(0, width.isFinite ? width : 0) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous) }

    var body: some View {
        ZStack {
            if let urlStr = url, !urlStr.isEmpty,
               let imageURL = URL(string: urlStr.replacingOccurrences(of: "http://", with: "https://")) {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    case .failure: fallback
                    default: Color.surface2.pbShimmer()
                    }
                }
            } else {
                fallback
            }
            sheen
        }
        .frame(width: w, height: w * 1.5)
        .clipShape(shape)
        .coverShadow(lifted: lifted)
        .scaleEffect(lifted && !reduceMotion ? 1.04 : 1)
        .offset(y: lifted && !reduceMotion ? -8 : 0)
        .animation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(CW.d3), value: lifted)
        .id(url)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(author.map { "\(title), by \($0)" } ?? title)
        .accessibilityHidden(title.isEmpty) // no title: decorative, the row names the book
    }

    /// The web's `.pb-cover::after`: left-edge highlight and shade bands, top
    /// gloss, 1 px inner line.
    private var sheen: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: .white.opacity(0.24), location: 0),
                .init(color: .white.opacity(0), location: 0.024),
                .init(color: .black.opacity(0.16), location: 0.034),
                .init(color: .black.opacity(0), location: 0.075),
            ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [
                .init(color: .white.opacity(0.09), location: 0),
                .init(color: .white.opacity(0), location: 0.32),
            ], startPoint: .top, endPoint: .bottom)
            shape.strokeBorder(.black.opacity(0.07), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    /// Typeset stand-in: palette tint, title top-left, author at the foot, a
    /// 7 pt darker spine. Text hides on covers too small to read it.
    private var fallback: some View {
        let paper = Color(rgb: 0xF6F6F4)
        return ZStack(alignment: .leading) {
            Color(rgb: CoverMath.fallbackHex[CoverMath.fallbackIndex(title)])
            Rectangle().fill(.black.opacity(0.28)).frame(width: 7)
            if w >= 44, !title.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.geist(min(22, max(10, w * 0.12)), .semibold))
                        .tracking(-0.025 * min(22, max(10, w * 0.12)))
                        .lineSpacing(0)
                        .lineLimit(5)
                    Spacer(minLength: 0)
                    if let author, w >= 64 {
                        Text(author).font(.geist(11)).opacity(0.8).lineLimit(1)
                    }
                }
                .foregroundStyle(paper)
                .multilineTextAlignment(.leading)
                .padding(EdgeInsets(top: w * 0.12, leading: 7 + w * 0.09, bottom: w * 0.10, trailing: w * 0.09))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Printed on the cover, so it scales with the cover, not with Dynamic Type.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
    }
}
