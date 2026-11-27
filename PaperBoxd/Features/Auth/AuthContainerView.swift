import SwiftUI

/// The front door as a native stack: Welcome is the root; sign in and create
/// account share one pushed page and swap in place (crossfade + 12 pt rise);
/// the one-time code pushes over sign in. Back and the edge swipe come free.
struct AuthContainerView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var viewModel = AuthViewModel()

    private enum Route: Hashable { case form, code }

    var body: some View {
        NavigationStack(path: path) {
            WelcomeView(viewModel: viewModel)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .form: AuthFormPage(viewModel: viewModel)
                    case .code: OTPView(viewModel: viewModel)
                    }
                }
        }
        .tint(Color.ink)
        // The wall is night, so its status bar is light; lifts as soon as a form pushes.
        .preference(key: NightWindowPreferenceKey.self, value: viewModel.mode == .welcome)
        .onAppear {
            viewModel.onAuthSuccess = { [weak appState] token, user, refreshToken in
                UINotificationFeedbackGenerator().notificationOccurred(.success) // the page leaves with it
                appState?.signedIn(token: token, user: user, refreshToken: refreshToken)
            }
        }
    }

    /// The stack mirrors `viewModel.mode`; a back tap or swipe writes the
    /// shallower mode back.
    private var path: Binding<[Route]> {
        Binding {
            switch viewModel.mode {
            case .welcome: []
            case .login, .register: [.form]
            case .loginOTP: [.form, .code]
            }
        } set: { newPath in
            if newPath.isEmpty {
                viewModel.switchTo(.welcome)
            } else if newPath.count == 1, viewModel.mode == .loginOTP {
                viewModel.switchTo(.login)
            }
        }
    }
}

/// Sign in ↔ create account, swapped in place.
private struct AuthFormPage: View {
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if viewModel.mode == .register {
                RegisterView(viewModel: viewModel).transition(swap)
            } else {
                LoginView(viewModel: viewModel).transition(swap)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(CW.d3), value: viewModel.mode == .register)
    }

    private var swap: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity)
    }
}
