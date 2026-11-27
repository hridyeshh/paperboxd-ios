import SwiftUI

/// Sign in (AppAuth 02–05): Google first, then email, as on the web. Every
/// error is one line under the field it belongs to; the reset confirmation
/// sits at the top of the form.
struct LoginView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var showForgotOptions = false
    @State private var errorTrigger = 0
    @FocusState private var focused: Field?

    enum Field { case email, password }

    /// An empty email owns the error; anything else is the password's
    /// (missing, or the server's "invalid credentials").
    private var errorOnEmail: Bool { viewModel.email.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        AuthPage(title: "Read anything new?", subtitle: Text("Sign in to your account & save it.")) {
            if let ok = viewModel.successMessage {
                AuthNotice(text: ok).transition(.opacity)
            }
            GoogleButton { Task { await viewModel.loginWithGoogle() } }
                .disabled(viewModel.isLoading)
            OrDivider()
            emailField
            passwordField
            Button("Sign in", action: submit)
                .buttonStyle(CWButtonStyle(fullWidth: true, loading: viewModel.isLoading))
                .disabled(viewModel.isLoading)
            CWLinkButton("Send a one-time code") {
                retry { await viewModel.sendOTP() }
            }
            .frame(maxWidth: .infinity)
            .disabled(viewModel.isLoading)
        } footer: {
            AuthFooterLink(prompt: "New here?", link: "Create an account") { viewModel.switchTo(.register) }
        }
        .animation(.cwOut(CW.d2), value: viewModel.successMessage)
        .onChange(of: viewModel.errorMessage) { _, new in if new != nil { errorTrigger += 1 } }
        .sensoryFeedback(.warning, trigger: errorTrigger)
        .sensoryFeedback(.success, trigger: viewModel.successMessage) { _, new in new != nil }
        .confirmationDialog("How would you like to continue?", isPresented: $showForgotOptions, titleVisibility: .visible) {
            Button("Reset password via email") { retry { await viewModel.forgotPassword() } }
            Button("Send a one-time code") { retry { await viewModel.sendOTP() } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var emailField: some View {
        CWField("Email", error: errorOnEmail ? viewModel.errorMessage : nil, shake: errorTrigger,
                isFocused: focused == .email) {
            TextField("Email", text: $viewModel.email, prompt: fieldPrompt("you@example.com"))
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .focused($focused, equals: .email)
                .submitLabel(.next)
                .onSubmit { focused = .password }
                .frame(minHeight: 52)
        }
    }

    private var passwordField: some View {
        CWField(label: "Password", error: errorOnEmail ? nil : viewModel.errorMessage, shake: errorTrigger,
                isFocused: focused == .password) {
            Button("Forgot?") {
                if errorOnEmail {
                    viewModel.errorMessage = "Enter your email first."
                } else {
                    showForgotOptions = true
                }
            }
            .font(.geist(13, .semibold, relativeTo: .footnote))
            .foregroundStyle(Color.ink2)
        } box: {
            PasswordBox(label: "Password", placeholder: "••••••••", text: $viewModel.password,
                        focus: $focused, field: .password, onSubmit: submit)
        }
    }

    private func submit() { retry { await viewModel.login() } }

    /// Clears the line first so the same error twice still shakes and buzzes.
    private func retry(_ work: @escaping () async -> Void) {
        viewModel.errorMessage = nil
        Task { await work() }
    }
}
