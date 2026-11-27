import SwiftUI

/// The Cover Wall button: a pill, 16/600, pressed = 0.97 in d1, disabled = 40%,
/// loading = ring with the label hidden (width kept). One ink button per screen.
/// `icon: true` makes a circle of the size's height for an SF Symbol label;
/// give it an `.accessibilityLabel`.
struct CWButtonStyle: ButtonStyle {
    enum Kind { case ink, line, soft, paper, destructive, plain }
    enum Size {
        case lg, md, sm
        var height: CGFloat { switch self { case .lg: 50; case .md: 44; case .sm: 36 } }
        var fontSize: CGFloat { switch self { case .lg: 16; case .md: 15; case .sm: 14 } }
        var padding: CGFloat { switch self { case .lg: 22; case .md: 18; case .sm: 14 } }
    }

    var kind: Kind = .ink
    var size: Size = .lg
    var fullWidth = false
    var loading = false
    var icon = false

    func makeBody(configuration: Configuration) -> some View {
        CWButtonBody(configuration: configuration, style: self)
    }
}

private struct CWButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: CWButtonStyle
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fg: Color {
        switch style.kind {
        case .ink: .onInk
        case .destructive: .onInk  // light on Danger in light, dark on Danger in dark
        default: .ink
        }
    }

    private var bg: Color {
        switch style.kind {
        case .ink: .ink
        case .soft: .surface2
        case .paper: .surface
        case .destructive: .danger
        case .line, .plain: .clear
        }
    }

    var body: some View {
        configuration.label
            .font(.geist(style.size.fontSize, .semibold))
            .tracking(-0.01 * style.size.fontSize)
            .multilineTextAlignment(.center)
            .opacity(style.loading ? 0 : 1)
            .overlay { if style.loading { PBSpinner(tint: fg) } }
            .foregroundStyle(fg)
            .padding(.horizontal, style.icon ? 0 : style.size.padding)
            .frame(minWidth: style.icon ? style.size.height : nil,
                   maxWidth: style.fullWidth ? .infinity : nil,
                   minHeight: style.size.height)
            .background {
                // sh-1 only under the paper kind; text never casts a shadow.
                if style.kind == .paper { Capsule().fill(bg).coverShadow() } else { Capsule().fill(bg) }
            }
            .overlay { if style.kind == .line { Capsule().strokeBorder(Color.line2, lineWidth: 1) } }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.cwOut(CW.d1), value: configuration.isPressed)
    }
}
