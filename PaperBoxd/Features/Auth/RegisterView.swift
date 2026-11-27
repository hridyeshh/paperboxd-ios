import SwiftUI

/// Create account (AppAuth 06, 08): the same shape as sign in. The password
/// rule shows before a mistake; terms and privacy open the native legal sheet.
/// register() still wants a confirmPassword, so it is mirrored in on submit.
struct RegisterView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var legalSheet: LegalDocKind?
    @State private var errorTrigger = 0
    @FocusState private var focused: Field?

    enum Field { case email, password }

    /// Missing or weak passwords are the password's error; the rest (an
    /// empty email, the server's "already registered") belong to the email.
    private var errorOnPassword: Bool {
        !viewModel.email.trimmingCharacters(in: .whitespaces).isEmpty
            && (viewModel.password.isEmpty || PasswordStrength.from(viewModel.password) == .weak)
    }

    var body: some View {
        AuthPage(title: "Start your\nreading life.",
                 subtitle: Text("Track books, follow friends, get smarter recs the more you read.")) {
            GoogleButton { Task { await viewModel.loginWithGoogle() } }
                .disabled(viewModel.isLoading)
            OrDivider()
            CWField("Email", error: errorOnPassword ? nil : viewModel.errorMessage, shake: errorTrigger,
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
            CWField("Password", hint: "Upper and lower case, and a digit.",
                    error: errorOnPassword ? viewModel.errorMessage : nil, shake: errorTrigger,
                    isFocused: focused == .password) {
                PasswordBox(label: "Password", placeholder: "Min 8 characters", text: $viewModel.password,
                            focus: $focused, field: .password, newPassword: true, onSubmit: submit)
            }
            Button("Create account", action: submit)
                .buttonStyle(CWButtonStyle(fullWidth: true, loading: viewModel.isLoading))
                .disabled(viewModel.isLoading)
            Text("By continuing you agree to our [terms](paperboxd://terms) and [privacy policy](paperboxd://privacy).")
                .font(.geist(13, relativeTo: .footnote))
                .foregroundStyle(Color.muted)
                .tint(Color.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        } footer: {
            AuthFooterLink(prompt: "Already reading?", link: "Sign in") { viewModel.switchTo(.login) }
        }
        .onChange(of: viewModel.errorMessage) { _, new in if new != nil { errorTrigger += 1 } }
        .sensoryFeedback(.warning, trigger: errorTrigger)
        .environment(\.openURL, OpenURLAction { url in
            switch url.absoluteString {
            case "paperboxd://terms":   legalSheet = .terms;   return .handled
            case "paperboxd://privacy": legalSheet = .privacy; return .handled
            default:                    return .systemAction
            }
        })
        .sheet(item: $legalSheet) { kind in
            LegalSheetView(kind: kind)
        }
    }

    private func submit() {
        viewModel.errorMessage = nil // the same error twice still shakes
        viewModel.confirmPassword = viewModel.password
        Task { await viewModel.register() }
    }
}
