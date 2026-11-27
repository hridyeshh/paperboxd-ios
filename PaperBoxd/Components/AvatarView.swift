import SwiftUI

/// Photo when there is one, else initials (or a person glyph) on surface 2.
/// `progress` (0…1) draws the level ring: an ink arc on a line track, used
/// around the reader's own avatar.
struct AvatarView: View {
    let url: String?
    let size: CGFloat
    var ringColor: Color = .clear
    var ringWidth: CGFloat = 0
    var name: String? = nil
    var progress: Double? = nil

    var body: some View {
        face
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(ringColor, lineWidth: ringWidth))
            .padding(progress == nil ? 0 : ringInset)
            .overlay {
                if let progress {
                    let stroke = max(2, size * 0.05)
                    Circle().stroke(Color.line, lineWidth: stroke).padding(stroke / 2)
                    Circle()
                        .trim(from: 0, to: min(max(progress, 0), 1))
                        .stroke(Color.ink, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(stroke / 2)
                }
            }
    }

    private var ringInset: CGFloat { max(2, size * 0.05) + 3 }

    @ViewBuilder private var face: some View {
        if let urlStr = url, !urlStr.isEmpty, let imageURL = URL(string: urlStr) {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                case .empty: Color.surface2
                default: placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var initials: String {
        let parts = (name ?? "").split(whereSeparator: { $0 == " " || $0 == "_" || $0 == "." })
        return parts.prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    private var placeholder: some View {
        ZStack {
            Color.surface2
            if initials.isEmpty {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(Color.muted)
            } else {
                Text(initials)
                    .font(.geist(size * 0.36, .semibold))
                    .foregroundStyle(Color.ink)
                    .minimumScaleFactor(0.5)
            }
        }
        .accessibilityHidden(true)
    }
}
