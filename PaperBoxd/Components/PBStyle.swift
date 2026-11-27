import SwiftUI

/// Older shared kit. Its fonts now point at Geist / Geist Mono and its parts
/// render Cover Wall, so every caller is reskinned until screen phases move
/// them onto Theme.swift directly.
enum PB {
    // MARK: - Palette (no Cover Wall equivalent; screen phases replace these)

    static let terracotta = Color(red: 0.851, green: 0.467, blue: 0.341)
    static let terracottaDeep = Color(red: 0.420, green: 0.208, blue: 0.125)
    static let likeRed = Color(red: 0.843, green: 0.157, blue: 0.180)
    static var avatarGradient: LinearGradient {
        LinearGradient(colors: [terracotta, terracottaDeep],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: - Fonts

    // ponytail: alias until Phase 10 deletes it — the Wordmark face (Geist 600).
    static func wordmark(_ size: CGFloat) -> Font { .geist(size, .semibold) }
    // ponytail: alias until Phase 10 deletes it — Cover Wall has no serif.
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .geist(size, weight) }
    // ponytail: alias until Phase 10 deletes it — Cover Wall has no italic.
    static func serifItalic(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .geist(size, weight) }
    // ponytail: alias until Phase 10 deletes it.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .geistMono(size, weight) }
}

// MARK: - Eyebrow (the mono label)

struct Eyebrow: View {
    let text: String
    var color: Color = Color.muted
    var body: some View {
        Text(text).cw(.label).foregroundStyle(color)
    }
}

// MARK: - Section header (label + title 2 + optional trailing action)

struct SectionHeader<Trailing: View>: View {
    let eyebrow: String
    let title: String
    var titleColor: Color = Color.ink
    var eyebrowColor: Color = Color.muted
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: eyebrow, color: eyebrowColor)
                Text(title)
                    .cw(.title2)
                    .foregroundStyle(titleColor)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(eyebrow: String, title: String, titleColor: Color = Color.ink, eyebrowColor: Color = Color.muted) {
        self.eyebrow = eyebrow
        self.title = title
        self.titleColor = titleColor
        self.eyebrowColor = eyebrowColor
        self.trailing = EmptyView()
    }
}

// MARK: - "See all"

struct SeeAllButton: View {
    var label: String = "See all"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.geist(14, .medium, relativeTo: .footnote))
                .foregroundStyle(Color.muted)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pill button (Follow / Edit / Message)

/// ponytail: alias until Phase 10 deletes it. Every style renders the Cover
/// Wall button: primary/brutalPrimary = ink, ghost/brutalGhost = line.
struct PillButton: View {
    enum Style { case primary, ghost, brutalPrimary, brutalGhost }
    let title: String
    var systemImage: String? = nil
    var style: Style = .primary
    var loading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                if let icon = systemImage { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
            }
        }
        .buttonStyle(CWButtonStyle(kind: style == .primary || style == .brutalPrimary ? .ink : .line,
                                   size: .md, fullWidth: true, loading: loading))
        .disabled(loading)
    }
}

// MARK: - Shimmer

extension View {
    func pbShimmer() -> some View { overlay(PBShimmer()) }
}

/// A 1.4 s sheen across a skeleton; still under reduced motion.
private struct PBShimmer: View {
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: Color.surface3.opacity(0), location: 0.3),
                    .init(color: Color.surface3, location: 0.5),
                    .init(color: Color.surface3.opacity(0), location: 0.7),
                ]),
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: geo.size.width * 2)
            .offset(x: geo.size.width * phase)
            .opacity(reduceMotion ? 0 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}
