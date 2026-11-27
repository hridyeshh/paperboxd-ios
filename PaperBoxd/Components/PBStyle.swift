import SwiftUI

/// Cover Wall's small shared pieces: the label, section header, See all and
/// the loading sheen.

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
