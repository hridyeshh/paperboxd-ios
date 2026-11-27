import SwiftUI
import UIKit

// Cover Wall tokens the colour sets can't carry: type, motion, sizes, shadows.
// Colours live in Assets.xcassets (Color.paper, .ink, .muted, .line …).

// MARK: - Fonts

extension Font {
    /// Geist at a fixed weight; scales with Dynamic Type through `relativeTo`.
    static func geist(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(geistName(weight), size: size, relativeTo: style)
    }

    static func geistMono(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(geistMonoName(weight), size: size, relativeTo: style)
    }

    // ponytail: weights snap to the bundled statics (400/500/600/700/900, mono 400/500/600).
    static func geistName(_ weight: Font.Weight) -> String {
        switch weight {
        case .black: "Geist-Black"
        case .bold, .heavy: "Geist-Bold"
        case .semibold: "Geist-SemiBold"
        case .medium: "Geist-Medium"
        default: "Geist-Regular"
        }
    }

    static func geistMonoName(_ weight: Font.Weight) -> String {
        switch weight {
        case .semibold, .bold, .heavy, .black: "GeistMono-SemiBold"
        case .medium: "GeistMono-Medium"
        default: "GeistMono-Regular"
        }
    }
}

// MARK: - Type roles

/// The Foundations type scale. Apply with `.cw(.title2)`; use `.font` alone
/// where only a Font fits (e.g. inside a Text concatenation).
enum CWType {
    case largeTitle, title1, title2, title3, headline, body, callout, footnote, caption, label

    private var spec: (size: CGFloat, line: CGFloat, weight: Font.Weight, tracking: CGFloat, style: Font.TextStyle) {
        switch self {
        case .largeTitle: (34, 40, .semibold, -0.04, .largeTitle)
        case .title1: (28, 34, .semibold, -0.035, .title)
        case .title2: (22, 28, .semibold, -0.025, .title2)
        case .title3: (19, 24, .semibold, -0.016, .title3)
        case .headline: (17, 22, .semibold, 0, .headline)
        case .body: (16, 24, .regular, 0, .body)
        case .callout: (15, 22, .regular, 0, .callout)
        case .footnote: (13, 18, .regular, 0, .footnote)
        case .caption: (12, 16, .medium, 0, .caption)
        case .label: (11, 14, .medium, 0.12, .caption2)
        }
    }

    var size: CGFloat { spec.size }
    /// Tracking in points (the scale is written in em).
    var tracking: CGFloat { spec.tracking * spec.size }

    var font: Font { font(bold: false) }

    /// `bold` is the Bold Text setting: weights step up one.
    func font(bold: Bool) -> Font {
        var w = spec.weight
        if bold { w = w == .regular ? .medium : (w == .medium ? .semibold : .bold) }
        return self == .label ? .geistMono(spec.size, w, relativeTo: spec.style)
                              : .geist(spec.size, w, relativeTo: spec.style)
    }

    /// Extra leading to reach the scale's line height over the face's own.
    var lineSpacing: CGFloat {
        let name = self == .label ? Font.geistMonoName(spec.weight) : Font.geistName(spec.weight)
        let natural = UIFont(name: name, size: spec.size)?.lineHeight ?? spec.size * 1.2
        return max(0, spec.line - natural)
    }
}

private struct CWTypeModifier: ViewModifier {
    let type: CWType
    @Environment(\.legibilityWeight) private var legibility

    func body(content: Content) -> some View {
        content
            .font(type.font(bold: legibility == .bold))
            .tracking(type.tracking)
            .lineSpacing(type.lineSpacing)
            .textCase(type == .label ? .uppercase : nil)
    }
}

extension View {
    /// Font, tracking, leading and (for `.label`) uppercase for a type role.
    func cw(_ type: CWType) -> some View { modifier(CWTypeModifier(type: type)) }
}

// MARK: - Sizes, radii, spacing, motion

enum CW {
    // Radii
    static let coverRadius: CGFloat = 3
    static let innerRadius: CGFloat = 12
    static let cardRadius: CGFloat = 18

    // Spacing (4 pt grid)
    static let gutter: CGFloat = 20
    static let shelfGap: CGFloat = 12
    static let sectionGap: CGFloat = 32

    // Cover widths (2:3); any other width is allowed.
    static let coverXS: CGFloat = 32
    static let coverS: CGFloat = 48
    static let coverM: CGFloat = 72
    static let coverL: CGFloat = 104
    static let coverXL: CGFloat = 140
    static let coverHero: CGFloat = 180

    // Durations, seconds
    static let d1 = 0.12
    static let d2 = 0.20
    static let d3 = 0.32
    static let d4 = 0.56
}

extension Animation {
    /// --e-out
    static func cwOut(_ duration: Double = CW.d3) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: duration) }
    /// --e-io
    static func cwInOut(_ duration: Double = CW.d3) -> Animation { .timingCurve(0.65, 0, 0.35, 1, duration: duration) }
    /// --e-spring
    static let cwSpring: Animation = .bouncy(duration: 0.32)
}

// MARK: - Shadows

/// Shadows stay ink-dark in both schemes, as on the web.
private let shadowInk = Color(red: 17 / 255, green: 17 / 255, blue: 16 / 255)

extension View {
    /// sh-1 at rest, sh-2 when lifted. SwiftUI has no spread, so each is two
    /// stacked shadows tuned by eye against the boards.
    func coverShadow(lifted: Bool = false) -> some View {
        self
            .shadow(color: shadowInk.opacity(lifted ? 0.05 : 0.06), radius: lifted ? 1 : 0.5, y: lifted ? 2 : 1)
            .shadow(color: shadowInk.opacity(lifted ? 0.32 : 0.22), radius: lifted ? 15 : 5, y: lifted ? 20 : 5)
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Glass

extension View {
    /// The boards' floating glass circle (close buttons, camera controls):
    /// Liquid Glass on iOS 26, material with a hairline on 18–25. System bars
    /// and sheets draw their own glass; never put this on them.
    func cwGlassCircle() -> some View { cwGlass(in: Circle()) }

    /// The same glass in any round shape (the dock's capsule and field).
    @ViewBuilder func cwGlass<S: InsettableShape>(in shape: S) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.line2, lineWidth: 0.5))
                .shadow(color: shadowInk.opacity(0.16), radius: 14, y: 10)
        }
    }
}
