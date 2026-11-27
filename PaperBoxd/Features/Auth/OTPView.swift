import SwiftUI

/// One-time code (AppAuth 07): six mono boxes over a hidden one-time-code
/// field, so paste and autofill fill all six and the sixth digit signs in.
struct OTPView: View {
    @ObservedObject var viewModel: AuthViewModel
    @FocusState private var fieldFocused: Bool
    @State private var errorTrigger = 0

    private let length = 6

    var body: some View {
        AuthPage(title: "Enter your code.",
                 subtitle: Text("Sent to ") + Text(viewModel.otpEmail).foregroundStyle(Color.ink)) {
            VStack(alignment: .leading, spacing: 7) {
                boxes
                if let msg = viewModel.errorMessage {
                    Text(msg).font(.geist(13, relativeTo: .footnote)).foregroundStyle(Color.danger)
                }
            }
            resendRow
            Button("Sign in") {
                viewModel.errorMessage = nil
                Task { await viewModel.verifyOTP() }
            }
            .buttonStyle(CWButtonStyle(fullWidth: true, loading: viewModel.isLoading))
            .disabled(viewModel.otpCode.count < length || viewModel.isLoading)
            CWLinkButton("Use a different email") { viewModel.switchTo(.login) }
                .frame(maxWidth: .infinity)
        }
        .onAppear { fieldFocused = true }
        .onChange(of: viewModel.errorMessage) { _, new in if new != nil { errorTrigger += 1 } }
        .sensoryFeedback(.warning, trigger: errorTrigger)
    }

    private var boxes: some View {
        ZStack {
            TextField("Six digit code", text: $viewModel.otpCode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($fieldFocused)
                .opacity(0.001)
                .frame(height: 1)
                .onChange(of: viewModel.otpCode) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(length))
                    if digits != newValue { viewModel.otpCode = digits }
                    if digits.count == length {
                        viewModel.errorMessage = nil
                        Task { await viewModel.verifyOTP() }
                    }
                }

            HStack(spacing: 8) {
                ForEach(0..<length, id: \.self) { idx in
                    OTPBox(digit: digit(at: idx),
                           isActive: fieldFocused && viewModel.otpCode.count == idx,
                           isError: viewModel.errorMessage != nil)
                }
            }
            .shake(trigger: errorTrigger)
            .contentShape(Rectangle())
            .onTapGesture { fieldFocused = true }
            .accessibilityHidden(true) // the hidden field carries the code for VoiceOver
        }
    }

    @ViewBuilder
    private var resendRow: some View {
        HStack {
            if viewModel.otpCountdown > 0 {
                Text("Expires in \(formatCountdown(viewModel.otpCountdown))")
                    .font(.geist(13, relativeTo: .footnote))
                    .monospacedDigit()
                    .foregroundStyle(Color.muted)
                Spacer()
                Text("Resend")
                    .font(.geist(14, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.muted)
            } else {
                Text("Code expired")
                    .font(.geist(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ink)
                Spacer()
                Button("Resend code") {
                    viewModel.errorMessage = nil
                    Task { await viewModel.sendOTP() }
                }
                .font(.geist(14, .semibold, relativeTo: .subheadline))
                .underline(color: Color.line2)
                .foregroundStyle(Color.ink)
                .frame(minHeight: 44)
            }
        }
        .frame(minHeight: 44)
    }

    private func digit(at idx: Int) -> String {
        let arr = Array(viewModel.otpCode)
        return idx < arr.count ? String(arr[idx]) : ""
    }

    private func formatCountdown(_ s: Int) -> String {
        String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// One box: 60 tall, radius 12, Geist Mono 22/600; the active one takes the
/// ink ring and a blinking caret.
private struct OTPBox: View {
    let digit: String
    let isActive: Bool
    let isError: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous) }

    var body: some View {
        ZStack {
            if digit.isEmpty {
                if isActive { caret }
            } else {
                Text(digit)
                    .font(.geistMono(22, .semibold, relativeTo: .title2))
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Color.surface, in: shape)
        .overlay {
            shape.strokeBorder(isError ? Color.danger : isActive ? Color.ink : Color.line2,
                               lineWidth: isError || isActive ? 1.5 : 1)
        }
        .animation(.cwOut(CW.d1), value: isActive)
        .animation(.cwOut(CW.d1), value: digit)
    }

    /// 2 × 26 ink, 1 s steps; still under reduced motion.
    private var caret: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let on = reduceMotion || Int(timeline.date.timeIntervalSinceReferenceDate / 0.5) % 2 == 0
            Rectangle().fill(Color.ink).frame(width: 2, height: 26).opacity(on ? 1 : 0)
        }
    }
}
