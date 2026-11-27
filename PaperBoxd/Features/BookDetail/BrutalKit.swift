import SwiftUI

// MARK: - Old brutal palette → Cover Wall tokens
//
// ponytail: alias until Phase 10 deletes it. Screen phases swap each call
// site to the token directly. crimson/accent have no Cover Wall equivalent,
// so they read as ink (fills already carry cream/paper text).
enum BK {
    static let paper  = Color.paper     // ponytail: alias until Phase 10 deletes it
    static let paper2 = Color.surface2  // ponytail: alias until Phase 10 deletes it
    static let card   = Color.surface   // ponytail: alias until Phase 10 deletes it
    static let ink    = Color.ink       // ponytail: alias until Phase 10 deletes it
    static let muted  = Color.muted     // ponytail: alias until Phase 10 deletes it
    static let accent = Color.ink       // ponytail: alias until Phase 10 deletes it

    static let crimson = Color.ink      // ponytail: alias until Phase 10 deletes it
    static let ochre   = Color(hex: "C9962B")
    static let forest  = Color(hex: "1B4B3C")
    static let cream   = Color.onInk    // ponytail: alias until Phase 10 deletes it
    static let field   = Color.surface2 // ponytail: alias until Phase 10 deletes it
    static let sepia   = Color.muted    // ponytail: alias until Phase 10 deletes it
    static let sage    = Color(hex: "2F7D5A") // "available" affirmation
    static let plank   = Color(hex: "3A2C1C") // shelf board and its shadow
}

// MARK: - Shared brutalist animation primitives
//
// Three reusable pieces, mirroring the design spec:
//   1. popEffect        — scale 0.6→1.35→1.0 + rotate -12°→4°→0°, ease-out ~0.3s.
//                         Reused for: like-on, star-fill.
//   2. BrutalButtonStyle — offset hard shadow; on press the face translates into
//                         its own shadow (shadow collapses to 0). Instant, no easing.
//   3. brutalReveal      — quick drop-in transition for the rate / review panels.

// MARK: 1 — Pop keyframe

private struct PopValues {
    var scale: CGFloat = 1.0
    var rotation: CGFloat = 0.0
}

private struct PopEffect: ViewModifier {
    /// Bump this to fire the pop once (e.g. an Int incremented only on like-on).
    var trigger: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: PopValues(), trigger: trigger) { view, val in
            view.scaleEffect(val.scale).rotationEffect(.degrees(val.rotation))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(0.6,  duration: 0.001)
                SpringKeyframe(1.35, duration: 0.14, spring: .snappy)
                SpringKeyframe(1.0,  duration: 0.18, spring: .bouncy)
            }
            KeyframeTrack(\.rotation) {
                CubicKeyframe(-12, duration: 0.001)
                CubicKeyframe(4,   duration: 0.14)
                CubicKeyframe(0,   duration: 0.18)
            }
        }
    }
}

extension View {
    /// Fires the shared pop keyframe each time `trigger` changes.
    func popEffect(trigger: Int) -> some View { modifier(PopEffect(trigger: trigger)) }
}

// MARK: 2 — Button (now the Cover Wall pill)

/// ponytail: alias until Phase 10 deletes it. Renders the Cover Wall pill:
/// `fill` behind the label, a Line 2 hairline (visible on paper fills, lost on
/// ink), press = 0.97 in d1. The shadow/border/offset arguments are ignored.
struct BrutalButtonStyle: ButtonStyle {
    var fill: Color
    var shadowColor: Color = BK.ink
    var border: Color = BK.ink
    var borderWidth: CGFloat = 2.5
    var offset: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        BrutalButtonBody(configuration: configuration, fill: fill)
    }
}

private struct BrutalButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.line2, lineWidth: 1))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.cwOut(CW.d1), value: configuration.isPressed)
    }
}

// MARK: 3 — Panel reveal transition

extension AnyTransition {
    /// Quick drop-in used by both the rate and review panels.
    static var brutalReveal: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .top).combined(with: .opacity),
            removal: .opacity
        )
    }
}

// MARK: 4 — Plate (now a surface card)

extension View {
    /// ponytail: alias until Phase 10 deletes it. A Cover Wall card: `fill`
    /// (surface by default), 18 pt corners, a Line hairline, no offset shadow.
    /// border/borderWidth/offset are ignored.
    func brutalPlate(
        fill: Color = .surface,
        border: Color = BK.ink,
        borderWidth: CGFloat = 2,
        offset: CGFloat = 5
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return background(fill, in: shape)
            .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
    }
}

// MARK: 5 — Hazard hatch

/// 45° stripe fill. Marks destructive controls without spending a colour on
/// them, so the palette stays monochrome.
struct HatchFill: View {
    var ink: Color = BK.ink
    var stripe: Color = Color(red: 0.200, green: 0.200, blue: 0.180) // #33332e
    var period: CGFloat = 14

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ink))
            let span = size.width + size.height
            var x = -size.height
            while x < span {
                let bar = Path { p in
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    p.addLine(to: CGPoint(x: x + size.height + period / 2, y: 0))
                    p.addLine(to: CGPoint(x: x + period / 2, y: size.height))
                    p.closeSubpath()
                }
                context.fill(bar, with: .color(stripe))
                x += period
            }
        }
        .drawingGroup()
    }
}
