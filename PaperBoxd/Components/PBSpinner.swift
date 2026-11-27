import SwiftUI

/// The inline wait: a 16 pt ring, 1.75 stroke, 0.7 s a turn. Full-screen
/// waits use `BookLoader`; known shapes use a skeleton.
struct PBSpinner: View {
    var tint: Color = .muted
    var size: CGFloat = 16

    var body: some View {
        // ponytail: keeps turning under reduced motion — it is a progress
        // indicator (as the system's is), not decoration.
        TimelineView(.animation) { ctx in
            let turn = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.7) / 0.7
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(tint, lineWidth: 1.75)
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

/// The Shelf fill loader: three outlined slots take a cover each, then
/// clear — 2.4 s a cycle, 0.3 s apart. Widths: 30 menus, 44 default, 56 full
/// screen. Reduced motion shows three still covers and lets the caption talk.
struct BookLoader: View {
    var width: CGFloat = 44
    var caption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let covers: [UInt32] = [0x4A3B5C, 0x7A5A3A, 0x34506B]

    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation(paused: reduceMotion)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: width * 0.22) {
                    ForEach(0..<3, id: \.self) { i in slot(i, t: t) }
                }
            }
            if let caption {
                Text(caption).cw(.label).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption ?? "Loading")
    }

    private func slot(_ i: Int, t: Double) -> some View {
        let p = (t - Double(i) * 0.3).truncatingRemainder(dividingBy: 2.4) / 2.4
        let state = reduceMotion ? (opacity: 1.0, dy: 0.0) : Self.drop(p < 0 ? p + 1 : p)
        let shape = RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
        return shape
            .strokeBorder(Color.line2, lineWidth: 1.5)
            .frame(width: width, height: width * 1.5)
            .overlay {
                shape.fill(Color(rgb: Self.covers[i]))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(.black.opacity(0.26)).frame(width: width * 0.09)
                    }
                    .clipShape(shape)
                    .coverShadow()
                    .opacity(state.opacity)
                    .offset(y: state.dy)
            }
    }

    /// The board's aDrop keyframes: drop in over 0–14% (e-out), hold to 72%,
    /// fade by 86%, empty to 100%.
    private static func drop(_ p: Double) -> (opacity: Double, dy: Double) {
        func easeOut(_ k: Double) -> Double { 1 - pow(1 - k, 3) }
        switch p {
        case ..<0.14:
            let e = easeOut(p / 0.14)
            return (e, -14 * (1 - e))
        case ..<0.72: return (1, 0)
        case ..<0.86: return (1 - easeOut((p - 0.72) / 0.14), 0)
        default: return (0, 0)
        }
    }
}
