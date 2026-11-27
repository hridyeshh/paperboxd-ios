import SwiftUI

/// Entry point for the post-registration onboarding flow (AppOnboarding):
/// name and genres push under a fixed top bar (back + three progress bars);
/// the first match takes the whole screen.
struct OnboardingContainerView: View {
    let user: User
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var viewModel: OnboardingViewModel

    init(user: User) {
        self.user = user
        _viewModel = StateObject(wrappedValue: OnboardingViewModel(user: user))
    }

    private var showsTopBar: Bool { viewModel.step == .username || viewModel.step == .genres }

    var body: some View {
        VStack(spacing: 0) {
            if showsTopBar {
                OnboardingTopBar(step: viewModel.step, onBack: viewModel.back)
                    .transition(.opacity)
            }
            ZStack { stepContent }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .background(Color.paper.ignoresSafeArea())
        .animation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(CW.d3), value: viewModel.step)
        .onAppear {
            viewModel.onUsernameSet = { [weak appState] uname in
                appState?.setOnboardingUsername(uname)
            }
            viewModel.onFinished = { [weak appState] in
                appState?.finishOnboarding()
            }
            Analytics.track("onboarding_started", metadata: ["entry_step": "username"])
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.step {
        case .username:
            UsernameStepView(viewModel: viewModel).transition(push)
        case .genres:
            GenresStepView(viewModel: viewModel).transition(push)
        case .ahaLoading:
            AhaLoadingView().transition(.opacity)
        case .ahaReveal:
            AhaRevealView(viewModel: viewModel).transition(.opacity)
        }
    }

    /// Forward slides in from the trailing edge; back reverses.
    private var push: AnyTransition {
        if reduceMotion { return .opacity }
        return viewModel.movingBack
            ? .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))
            : .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
    }
}

// MARK: - Top bar

/// Glass back circle plus three 4 pt bars (name, genres, first match). A bar
/// fills to 50% on entering its step and to 100% on Continue, d4 e-out.
private struct OnboardingTopBar: View {
    let step: OnboardingViewModel.Step
    let onBack: () -> Void
    @State private var entered = false

    private var fills: [CGFloat] {
        guard entered else { return [0, 0, 0] }
        return step == .username ? [0.5, 0, 0] : [1, 0.5, 0]
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44)
                    .cwGlassCircle()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            // Nothing sits behind the name step; keep the slot so the bars stay put.
            .opacity(step == .genres ? 1 : 0)
            .disabled(step != .genres)
            .accessibilityHidden(step != .genres)

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(Color.surface3)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule().fill(Color.ink).frame(width: geo.size.width * fills[i])
                            }
                        }
                        .frame(height: 4)
                }
            }
            .animation(.cwOut(CW.d4), value: fills)
            .accessibilityElement()
            .accessibilityLabel("Step \(step == .username ? 1 : 2) of 3")
        }
        .padding(.horizontal, CW.gutter)
        .frame(height: 56)
        .onAppear { entered = true }
    }
}

// MARK: - Shared pieces

/// Title 1 (line breaks kept) over a muted callout.
struct OnboardingHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).cw(.title1).foregroundStyle(Color.ink)
            Text(subtitle).cw(.callout).foregroundStyle(Color.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
        .padding(.bottom, 22)
    }
}

/// The bar every step ends on: a note on the left, Continue on the right,
/// blurred paper with a hairline on top. Sits in the bottom safe area, so it
/// rides up with the keyboard.
struct OnboardingBar: View {
    let note: String
    var title = "Continue"
    var isEnabled = true
    var isLoading = false
    let action: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { noteText; Spacer(minLength: 0); button }
            VStack(alignment: .leading, spacing: 10) { noteText; button }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background {
            Rectangle().fill(.ultraThinMaterial)
                .overlay(Color.paper.opacity(0.88))
                .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var noteText: some View {
        Text(note).cw(.footnote).foregroundStyle(Color.muted)
    }

    private var button: some View {
        Button(action: action) {
            Text(title).frame(minWidth: 106) // 150 wide with the pill's padding
        }
        .buttonStyle(CWButtonStyle(loading: isLoading))
        .disabled(!isEnabled || isLoading)
        .fixedSize()
    }
}
