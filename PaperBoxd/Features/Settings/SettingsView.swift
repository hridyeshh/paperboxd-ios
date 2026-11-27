import SwiftUI

/// Settings (AppSettings 01–02, 07): a native grouped `Form` on paper, rows on
/// surface with icon tiles, values in mono. Presented as a sheet from the
/// profile.
///
/// Sign out asks first, then routes through `onSignOut` (wired to
/// `AppState.signOut()` by the presenter). Account deletion calls
/// `DELETE /api/v1/users/me`. "Free scans remaining" reads the live quota
/// persisted after each scan.
struct SettingsView: View {
    let profile: UserProfile
    var onSignOut: () -> Void
    /// Opens the Fusion link window; nil hides the row.
    var onCreateFusion: (() -> Void)? = nil

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pb_scans_remaining") private var scansRemaining: Int = 3
    @AppStorage("pb_scans_unlimited") private var scansUnlimited = false
    @State private var showDeleteSheet = false
    @State private var showImport = false
    @State private var showRateAlert = false
    @State private var showSignOut = false
    @State private var shareItem: ShareItem?
    @State private var isPublic: Bool
    @State private var followRequests: [FollowRequestUser] = []

    init(profile: UserProfile, onSignOut: @escaping () -> Void, onCreateFusion: (() -> Void)? = nil) {
        self.profile = profile
        self.onSignOut = onSignOut
        self.onCreateFusion = onCreateFusion
        _isPublic = State(initialValue: profile.isPublic)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    privacySection
                    accountSection
                    scanSection
                    if onCreateFusion != nil { fusionSection }
                    dataSection
                    discoverSection
                    aboutSection
                    leaveSection
                }
                .listRowBackground(Color.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Color.paper)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { if !isPublic { await loadFollowRequests() } }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showImport) {
                GoodreadsImportView()
                    .presentationDetents([.large])
                    .presentationBackground(Color.surface)
            }
            .sheet(isPresented: $showDeleteSheet) {
                DeleteAccountSheet(onDeleted: onSignOut)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
                    .presentationBackground(Color.surface)
            }
            .alert("Rate Paperboxd", isPresented: $showRateAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("We'll enable ratings once we're live on the App Store. Thank you for your support!")
            }
            .alert("Sign out of Paperboxd?", isPresented: $showSignOut) {
                Button("Cancel", role: .cancel) {}
                Button("Sign out", role: .destructive, action: onSignOut)
            } message: {
                Text("Your shelves stay saved. Sign in again any time.")
            }
        }
        .tint(Color.ink)
        .presentationBackground(Color.paper)
    }

    // MARK: - Privacy

    private var privacySection: some View {
        Section {
            Toggle(isOn: Binding(get: { !isPublic }, set: { setPublic(!$0) })) {
                SettingsLabel(icon: "lock", title: "Private account",
                              subtitle: isPublic
                                ? "Anyone can see your shelves, thoughts and lists."
                                : "Only followers you approve can see your shelves.")
            }
            // Only meaningful while private; going public auto-accepts everyone
            // who was waiting, so the list empties itself.
            if !isPublic {
                NavigationLink {
                    FollowRequestsView(requests: $followRequests, respond: respond)
                } label: {
                    SettingsLabel(icon: "person.2", title: "Follow requests") {
                        if !followRequests.isEmpty { CountBadge(count: followRequests.count) }
                    }
                }
            }
        } header: { SettingsHeader("Privacy") }
    }

    private func setPublic(_ newValue: Bool) {
        let previous = isPublic
        isPublic = newValue
        Task {
            do {
                let _: UserProfile = try await APIClient.shared.request(
                    path: Endpoints.visibility,
                    method: .patch,
                    body: ["is_public": newValue],
                    requiresAuth: true
                )
                if newValue {
                    followRequests = []
                } else {
                    await loadFollowRequests()
                }
            } catch {
                isPublic = previous
            }
        }
    }

    private func loadFollowRequests() async {
        let response: FollowRequestsResponse? = try? await APIClient.shared.request(
            path: Endpoints.followRequests,
            method: .get,
            requiresAuth: true
        )
        followRequests = response?.requests ?? []
    }

    /// Confirms or declines one request; the list view removes the row.
    private func respond(to username: String, accept: Bool) async -> Bool {
        let path = Endpoints.followRequest(username: username)
        do {
            if accept {
                let _: FollowResponse = try await APIClient.shared.request(path: path, method: .post, requiresAuth: true)
            } else {
                let _: Empty = try await APIClient.shared.request(path: path, method: .delete, requiresAuth: true)
            }
            return true
        } catch {
            // Leave the row in place; the next open re-fetches the truth.
            return false
        }
    }

    // MARK: - Account, Scan & Know, Fusion

    private var accountSection: some View {
        Section {
            NavigationLink {
                ChangePasswordView(email: appState.currentUser?.email)
            } label: {
                SettingsLabel(icon: "key", title: "Reset your password",
                              subtitle: "No in-app change · reset by email")
            }
        } header: { SettingsHeader("Account") }
    }

    private var scanSection: some View {
        Section {
            SettingsLabel(icon: "barcode.viewfinder", title: "Free scans remaining") {
                SettingsValue(scansUnlimited ? "Unlimited" : (scansRemaining == 0 ? "None left" : "\(scansRemaining) left"))
            }
        } header: { SettingsHeader("Scan & Know") }
    }

    private var fusionSection: some View {
        Section {
            Button { onCreateFusion?() } label: {
                SettingsLabel(icon: "circle.lefthalf.filled", title: "Create a Fusion") { RowChevron() }
            }
        } header: { SettingsHeader("Fusion") }
    }

    // MARK: - Your data, Discover

    private var dataSection: some View {
        Section {
            Button { showImport = true } label: {
                SettingsLabel(icon: "square.and.arrow.down", title: "Import from Goodreads") { RowChevron() }
            }
        } header: { SettingsHeader("Your data") }
    }

    private var discoverSection: some View {
        Section {
            Button {
                if let url = URL(string: "https://paperboxd.in") { shareItem = ShareItem(url: url) }
            } label: {
                SettingsLabel(icon: "person.badge.plus", title: "Invite friends") { RowChevron() }
            }
            Button {
                // TODO: Replace with SKStoreReviewController after App Store submission
                showRateAlert = true
            } label: {
                SettingsLabel(icon: "star", title: "Rate Paperboxd") { RowChevron() }
            }
        } header: { SettingsHeader("Discover") }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section {
            NavigationLink { LegalView(content: .privacyPolicy) } label: {
                SettingsLabel(icon: "info.circle", title: "Privacy Policy")
            }
            NavigationLink { LegalView(content: .termsOfService) } label: {
                SettingsLabel(icon: "book", title: "Terms of Service")
            }
            NavigationLink { FontLicensesView() } label: {
                SettingsLabel(icon: "textformat", title: "Font licences")
            }
            SettingsLabel(icon: "globe", title: "Version") {
                SettingsValue(Bundle.main.appVersionString)
            }
        } header: { SettingsHeader("About") }
    }

    // MARK: - Sign out, Delete account

    private var leaveSection: some View {
        Section {
            Button { showSignOut = true } label: {
                SettingsLabel(icon: "rectangle.portrait.and.arrow.right", title: "Sign out")
            }
            Button { showDeleteSheet = true } label: {
                SettingsLabel(icon: "trash", title: "Delete account", tone: .danger)
            }
        } footer: {
            if let email = appState.currentUser?.email, !email.isEmpty {
                Text("Signed in as \(email)")
                    .font(.geist(13, relativeTo: .footnote))
                    .foregroundStyle(Color.muted)
                    .padding(.top, 6)
            }
        }
    }
}

// MARK: - Row parts

/// A section header: mono label, muted.
private struct SettingsHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).cw(.label).foregroundStyle(Color.muted) }
}

/// Icon tile, title (+ optional sub-line) and a trailing accessory.
private struct SettingsLabel<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var tone: Color = .ink
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tone)
                .frame(width: 30, height: 30)
                .background(Color.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(tone)
                if let subtitle {
                    Text(subtitle)
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

extension SettingsLabel where Trailing == EmptyView {
    init(icon: String, title: String, subtitle: String? = nil, tone: Color = .ink) {
        self.init(icon: icon, title: title, subtitle: subtitle, tone: tone) { EmptyView() }
    }
}

/// The value on the right of a row, in mono.
private struct SettingsValue: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.geistMono(13, .medium, relativeTo: .footnote))
            .foregroundStyle(Color.muted)
            .lineLimit(1)
    }
}

/// The list chevron for rows that open a sheet (NavigationLink draws its own).
private struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

// MARK: - 03 Follow requests

/// Requests for a private account: Confirm or Decline in place; a confirmed
/// row says so and fades out.
struct FollowRequestsView: View {
    @Binding var requests: [FollowRequestUser]
    let respond: (_ username: String, _ accept: Bool) async -> Bool

    @State private var confirmed: Set<String> = []
    @State private var busy: Set<String> = []
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let pending = requests.count - confirmed.count
                if requests.isEmpty {
                    Text("No follow requests right now.")
                        .cw(.callout)
                        .foregroundStyle(Color.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                } else if pending > 0 {
                    Text(pending == 1 ? "1 follow request" : "\(pending) follow requests")
                        .cw(.label)
                        .foregroundStyle(Color.muted)
                        .padding(.horizontal, CW.gutter)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                }
                ForEach(requests) { row($0) }
            }
        }
        .background(Color.paper)
        .navigationTitle("Follow requests")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ request: FollowRequestUser) -> some View {
        let done = confirmed.contains(request.username)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        return HStack(alignment: .center, spacing: 14) {
            AvatarView(url: request.avatarURL, size: 40, name: request.name.isEmpty ? request.username : request.name)
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text("@\(request.username)")
                        .font(.geist(16, .semibold, relativeTo: .headline))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Text(done ? "Now follows you" : "wants to follow you")
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !done {
                    HStack(spacing: 8) {
                        Button("Confirm") { answer(request.username, accept: true) }
                            .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                        Button("Decline") { answer(request.username, accept: false) }
                            .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                    }
                    .disabled(busy.contains(request.username))
                }
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
        .opacity(done ? 0.55 : 1)
        .transition(.opacity)
    }

    private func answer(_ username: String, accept: Bool) {
        busy.insert(username)
        Task {
            let ok = await respond(username, accept)
            busy.remove(username)
            guard ok else { return }
            if accept {
                withAnimation(.cwOut(CW.d2)) { _ = confirmed.insert(username) }
                try? await Task.sleep(for: .seconds(1.6))
            }
            withAnimation(.cwOut()) {
                requests.removeAll { $0.username == username }
                confirmed.remove(username)
            }
        }
    }
}

// MARK: - Reset password (no change endpoint → reset via email)

/// The backend exposes password *reset* (email link) but not an in-app change,
/// so this triggers the same forgot-password flow used on the auth screen.
struct ChangePasswordView: View {
    let email: String?

    @State private var isSending = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Text(email ?? "—")
                        .font(.geistMono(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } label: {
                    Text("Email").font(.geist(16, relativeTo: .body)).foregroundStyle(Color.ink)
                }
            } footer: {
                Text("We'll email a reset link to the address on your account. It works once and expires in 30 minutes.")
                    .font(.geist(13, relativeTo: .footnote))
                    .foregroundStyle(Color.muted)
            }
            .listRowBackground(Color.surface)

            Section {
                Button {
                    Task { await sendReset() }
                } label: {
                    HStack(spacing: 10) {
                        Text(isSending ? "Sending…" : "Send reset link")
                            .font(.geist(16, .semibold, relativeTo: .body))
                            .foregroundStyle(Color.ink)
                        if isSending { PBSpinner() }
                    }
                }
                .disabled(isSending || email == nil)
            } footer: {
                if let message {
                    Text(message)
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.ink2)
                }
            }
            .listRowBackground(Color.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper)
        .navigationTitle("Reset your password")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sendReset() async {
        guard let email else { return }
        isSending = true
        message = nil
        defer { isSending = false }
        do {
            struct FPResponse: Decodable {}
            let _: FPResponse = try await APIClient.shared.request(
                path: Endpoints.forgotPassword,
                method: .post,
                body: ["email": email]
            )
            message = "Reset link sent — check your inbox."
        } catch let e as APIError {
            message = e.errorDescription ?? "Couldn't send the reset link."
        } catch {
            message = "Couldn't send the reset link. Try again."
        }
    }
}

// MARK: - Legal

enum LegalContent {
    case privacyPolicy, termsOfService

    var title: String {
        switch self {
        case .privacyPolicy:  return "Privacy Policy"
        case .termsOfService: return "Terms of Service"
        }
    }

    var url: URL {
        switch self {
        case .privacyPolicy:  return URL(string: "https://paperboxd.in/privacy")!
        case .termsOfService: return URL(string: "https://paperboxd.in/terms")!
        }
    }

    var body: String {
        switch self {
        case .privacyPolicy:
            return """
            Paperboxd stores the reading data you give us — the books you log, \
            reviews, shelves, and profile details — to run the app and show your \
            activity to people you choose to share it with.

            We don't sell your data. Book metadata and ratings shown in the app \
            come from third-party sources (Google Books, Open Library, Hardcover).

            You can request deletion of your account and data at any time by \
            emailing paperboxd@gmail.com.

            For the full, current policy see paperboxd.in/privacy.
            """
        case .termsOfService:
            return """
            By using Paperboxd you agree to use it for personal, non-commercial \
            book tracking and to respect other readers in the community.

            You own the content you post. You grant us a licence to display it \
            within the app so your friends and followers can see your activity.

            The Scan & Know score is a recommendation aid, not a guarantee — \
            it's generated from community data and your reading history.

            We may update these terms as the app evolves. Continued use means \
            you accept the current terms. Full terms at paperboxd.in/terms.
            """
        }
    }
}

struct LegalView: View {
    let content: LegalContent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(content.body)
                    .cw(.body)
                    .foregroundStyle(Color.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Link(destination: content.url) {
                    Text("Read the full \(content.title.lowercased())")
                }
                .buttonStyle(CWButtonStyle(kind: .line, fullWidth: true))
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 24)
        }
        .background(Color.paper)
        .navigationTitle(content.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The OFL notices for the bundled fonts, read from the files shipped with them.
struct FontLicensesView: View {
    // ponytail: two fixed entries; the file names match Resources/Fonts.
    private static let fonts: [(name: String, file: String)] = [
        ("Geist and Geist Mono", "OFL"),
        ("Literata", "Literata-OFL"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(Self.fonts, id: \.file) { font in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(font.name).cw(.headline).foregroundStyle(Color.ink)
                        Text(Self.text(font.file))
                            .font(.geistMono(11, relativeTo: .caption2))
                            .foregroundStyle(Color.muted)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 24)
        }
        .background(Color.paper)
        .navigationTitle("Font licences")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func text(_ file: String) -> String {
        Bundle.main.url(forResource: file, withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            ?? "SIL Open Font License, Version 1.1"
    }
}

// MARK: - Version helper

extension Bundle {
    var appVersionString: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
