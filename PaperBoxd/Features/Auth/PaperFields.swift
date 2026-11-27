import SwiftUI

// The front-door kit (AppAuth, AppOnboarding): quiet paper pages, hairline
// fields with an ink focus ring, one line under the field that failed.

// MARK: - Page

/// A pushed auth page: Title 1 + callout header, a 16 pt form column, and an
/// optional footer that sits at the bottom until the form outgrows the screen.
struct AuthPage<Form: View, Footer: View>: View {
    let title: String
    let subtitle: Text
    @ViewBuilder let form: Form
    @ViewBuilder let footer: Footer

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).cw(.title1).foregroundStyle(Color.ink)
                        subtitle.cw(.callout).foregroundStyle(Color.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .padding(.bottom, 18)

                    VStack(alignment: .leading, spacing: 16) { form }

                    Spacer(minLength: 24)
                    footer.frame(maxWidth: .infinity)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 14)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarRole(.editor) // back button is the chevron alone
    }
}

extension AuthPage where Footer == EmptyView {
    init(title: String, subtitle: Text, @ViewBuilder form: () -> Form) {
        self.init(title: title, subtitle: subtitle, form: form, footer: { EmptyView() })
    }
}

/// "New here? **Create an account**" — one 44 pt button, muted then ink.
struct AuthFooterLink: View {
    let prompt: String
    let link: String
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            (Text(prompt + " ").foregroundStyle(Color.muted)
             + Text(link).font(.geist(15, .semibold, relativeTo: .callout)).foregroundStyle(Color.ink))
                .font(.geist(15, relativeTo: .callout))
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Field

/// A labelled field: 13/600 label (with an optional accessory such as
/// "Forgot?"), the 52 pt surface box, and one line below — the hint, or the
/// error in danger with a danger ring. `shake` bumps replay the error shake.
struct CWField<Box: View, Accessory: View>: View {
    let label: String
    var hint: String?
    var hintTone: Color = .muted
    var error: String?
    var shake = 0
    var isFocused: Bool
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let box: Box

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.geist(13, .semibold, relativeTo: .footnote)).foregroundStyle(Color.ink)
                Spacer(minLength: 8)
                accessory
            }
            box
                .font(.geist(16, relativeTo: .body))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(Color.surface, in: shape)
                .overlay {
                    shape.strokeBorder(error != nil ? Color.danger : isFocused ? Color.ink : Color.line2,
                                       lineWidth: error != nil || isFocused ? 1.5 : 1)
                }
                .shake(trigger: shake)
                .animation(.cwOut(CW.d1), value: isFocused)
            if let line = error ?? hint {
                Text(line)
                    .font(.geist(13, relativeTo: .footnote))
                    .foregroundStyle(error != nil ? Color.danger : hintTone)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension CWField where Accessory == EmptyView {
    init(_ label: String, hint: String? = nil, hintTone: Color = .muted, error: String? = nil,
         shake: Int = 0, isFocused: Bool, @ViewBuilder box: () -> Box) {
        self.init(label: label, hint: hint, hintTone: hintTone, error: error, shake: shake,
                  isFocused: isFocused, accessory: { EmptyView() }, box: box)
    }
}

/// The muted placeholder every field uses.
func fieldPrompt(_ text: String) -> Text { Text(text).foregroundStyle(Color.muted) }

/// Password box content: secure or plain text plus a "Show" / "Hide" toggle.
struct PasswordBox<Focus: Hashable>: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Focus?>.Binding
    let field: Focus
    var newPassword = false
    let onSubmit: () -> Void
    @State private var reveal = false

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if reveal {
                    TextField(label, text: $text, prompt: fieldPrompt(placeholder))
                } else {
                    SecureField(label, text: $text, prompt: fieldPrompt(placeholder))
                }
            }
            .textContentType(newPassword ? .newPassword : .password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .focused(focus, equals: field)
            .submitLabel(.go)
            .onSubmit(onSubmit)
            .frame(minHeight: 52)

            Button(reveal ? "Hide" : "Show") { reveal.toggle() }
                .font(.geist(13, .semibold, relativeTo: .footnote))
                .foregroundStyle(Color.muted)
                .frame(minHeight: 44)
                .accessibilityLabel(reveal ? "Hide password" : "Show password")
        }
    }
}

// MARK: - Buttons and lines

/// "Continue with Google" to Google's iOS branding guidelines: the four-colour
/// G at 20 pt, a neutral pill with Google's own stroke and text colours.
/// ponytail: Geist stands in for Roboto Medium so the app ships one family.
struct GoogleButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        Button(action: action) {
            HStack(spacing: 10) {
                Image("GoogleLogo").resizable().scaledToFit().frame(width: 20, height: 20)
                Text("Continue with Google")
            }
            .font(.geist(16, .medium, relativeTo: .body))
            .foregroundStyle(Color(rgb: dark ? 0xE3E3E3 : 0x1F1F1F))
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color(rgb: dark ? 0x131314 : 0xFFFFFF), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(rgb: dark ? 0x8E918F : 0x747775), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

/// "or" between two hairlines.
struct OrDivider: View {
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.line).frame(height: 1)
            Text("or").font(.geist(13, relativeTo: .footnote)).foregroundStyle(Color.muted)
            Rectangle().fill(Color.line).frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

/// The underlined text link (`a-link`): 15/600 ink, Line 2 underline, 44 pt tall.
struct CWLinkButton: View {
    let title: String
    var color: Color = .ink
    let action: () -> Void

    init(_ title: String, color: Color = .ink, action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.geist(15, .semibold, relativeTo: .callout))
                .underline(color: color.opacity(0.35))
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

/// A confirmation line on surface with a hairline (the reset-link note).
struct AuthNotice: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold))
            Text(text).font(.geist(14, relativeTo: .subheadline))
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeInOut(duration: 0.11), value: configuration.isPressed)
    }
}

// MARK: - Error shake

struct ShakeValues { var x: CGFloat = 0 }

/// The 6 pt, 0.36 s error shake (`auShake`); fires once per `trigger` bump.
/// Reduced motion: no shake, the danger ring and line carry it.
struct ShakeEffect: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = reduceMotion // the animator's closure is Sendable
        return content.keyframeAnimator(initialValue: ShakeValues(), trigger: trigger) { view, val in
            view.offset(x: still ? 0 : val.x)
        } keyframes: { _ in
            KeyframeTrack(\.x) {
                LinearKeyframe(-6, duration: 0.07)
                LinearKeyframe(5, duration: 0.07)
                LinearKeyframe(-3, duration: 0.07)
                LinearKeyframe(2, duration: 0.07)
                LinearKeyframe(0, duration: 0.08)
            }
        }
    }
}

extension View {
    func shake(trigger: Int) -> some View {
        modifier(ShakeEffect(trigger: trigger))
    }
}
