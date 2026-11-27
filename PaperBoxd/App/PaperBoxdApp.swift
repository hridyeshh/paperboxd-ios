import SwiftUI

@main
struct PaperBoxdApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase
    @State private var nightWindow = false

    init() {
        // Free-scan quota: 3 a month before the backend writes a real count.
        UserDefaults.standard.register(defaults: ["pb_scans_remaining": 3, "pb_scans_unlimited": false])

        // Every AsyncImage cover goes through URLSession.shared, whose default
        // cache (~512KB in memory) held a handful of covers — scrolling back up
        // a grid re-downloaded them. APIClient has its own uncached session.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)

        // Native bar titles in Geist: large 34/600 at −0.04 em, inline 17/600.
        // ponytail: scaled once at launch; a Dynamic Type change mid-session applies on next launch.
        if let large = UIFont(name: "Geist-SemiBold", size: 34), let inline = UIFont(name: "Geist-SemiBold", size: 17) {
            let bar = UINavigationBar.appearance()
            bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large), .kern: -1.36]
            bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline)]
        }
    }

    var body: some Scene {
        WindowGroup {
            rootView
                .environmentObject(appState)
                // Light only until Phase 10's dark pass; colour sets already carry Dark.
                // The sign-in wall asks for a night window so its status bar reads.
                .preferredColorScheme(nightWindow ? .dark : .light)
                .onPreferenceChange(NightWindowPreferenceKey.self) { nightWindow = $0 }
                .font(CWType.body.font)
                .background(Color.paper.ignoresSafeArea())
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { appState.recordDailyOpen() }
                }
                .onChange(of: appState.currentScreen) { _, _ in
                    appState.recordDailyOpen()
                }
                .onOpenURL { appState.handleIncomingURL($0) }
        }
    }

    @ViewBuilder
    private var rootView: some View {
        switch appState.currentScreen {
        case .splash:
            SplashView()
                .transition(.opacity)
        case .auth:
            AuthContainerView()
                .transition(.opacity)
        case .onboarding(let user):
            OnboardingContainerView(user: user)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .opacity
                ))
        case .main(let user):
            MainTabView(user: user)
                // Home fades in and rises 26 pt over d4.
                // ponytail: the whole shell rises; the board keeps the tab bar still.
                // Move the offset into the tab roots if that reads wrong on device.
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: 26)).animation(.cwOut(CW.d4)),
                    removal: .opacity
                ))
                .sheet(isPresented: $appState.showTempoPrompt) {
                    TempoPromptView(onDismiss: { appState.showTempoPrompt = false })
                }
        }
    }
}

/// Set by a screen that fills the window with night (the sign-in wall). The
/// root turns it into the window's colour scheme, since a nested
/// `.preferredColorScheme` loses to the root's and the status bar stays dark.
struct NightWindowPreferenceKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
