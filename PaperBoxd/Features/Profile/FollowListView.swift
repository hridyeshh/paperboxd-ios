import Combine
import SwiftUI

enum FollowListMode {
    case followers, following
}

@MainActor
final class FollowListViewModel: ObservableObject {
    @Published var users: [UserProfile] = []
    @Published var isLoading = true
    @Published var errorMessage: String?
    private var page = 1
    private var hasMore = true

    let username: String
    let mode: FollowListMode

    init(username: String, mode: FollowListMode) {
        self.username = username
        self.mode = mode
        Task { await fetch() }
    }

    func fetch() async {
        guard hasMore, !isLoading || users.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        let path = mode == .followers
            ? Endpoints.followers(username: username) + "?page=\(page)&page_size=30"
            : Endpoints.following(username: username) + "?page=\(page)&page_size=30"
        do {
            let resp: UserListResponse = try await APIClient.shared.request(
                path: path, method: .get, requiresAuth: true
            )
            users += resp.users
            page += 1
            hasMore = resp.users.count == 30
        } catch let e as APIError {
            errorMessage = e.errorDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// AppProfileSheets 02: one large sheet with both lists (segmented), search,
/// and a row per reader. Tapping a row pushes that profile inside the sheet.
struct FollowListsSheet: View {
    let username: String
    let followersCount: Int
    let followingCount: Int
    @State var mode: FollowListMode
    let viewer: User

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var path = NavigationPath()
    @State private var query = ""

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("List", selection: $mode) {
                    Text("Followers · \(followersCount.formatted())").tag(FollowListMode.followers)
                    Text("Following · \(followingCount.formatted())").tag(FollowListMode.following)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 8)
                // Both stay alive so switching doesn't refetch.
                ZStack {
                    FollowListView(username: username, mode: .followers, query: query) { path.append($0) }
                        .opacity(mode == .followers ? 1 : 0)
                        .allowsHitTesting(mode == .followers)
                    FollowListView(username: username, mode: .following, query: query) { path.append($0) }
                        .opacity(mode == .following ? 1 : 0)
                        .allowsHitTesting(mode == .following)
                }
            }
            .background(Color.surface)
            .navigationTitle(username)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(for: String.self) { name in
                ProfileView(username: name, viewer: viewer).environmentObject(appState)
            }
        }
        .tint(Color.ink)
        .sensoryFeedback(.selection, trigger: mode)
        .presentationDetents([.large])
        .presentationBackground(Color.surface)
    }
}

struct FollowListView: View {
    @StateObject private var vm: FollowListViewModel
    /// Filters the loaded page(s) by name or handle.
    var query: String = ""
    let onTapUser: (String) -> Void

    init(username: String, mode: FollowListMode, query: String = "", onTapUser: @escaping (String) -> Void) {
        _vm = StateObject(wrappedValue: FollowListViewModel(username: username, mode: mode))
        self.query = query
        self.onTapUser = onTapUser
    }

    private var shown: [UserProfile] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return vm.users }
        return vm.users.filter { $0.username.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }

    var body: some View {
        Group {
            if vm.isLoading && vm.users.isEmpty {
                PBSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = vm.errorMessage, vm.users.isEmpty {
                CalmState(.error(message: err, retry: { Task { await vm.fetch() } }))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if shown.isEmpty {
                EmptyTabState(icon: "person.2", message: query.isEmpty
                              ? (vm.mode == .followers ? "No followers yet" : "Not following anyone yet")
                              : "No one matches \u{201C}\(query)\u{201D}")
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { user in
                            UserRowView(user: user) { onTapUser(user.username) }
                                .onAppear {
                                    if user.id == vm.users.last?.id { Task { await vm.fetch() } }
                                }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct UserRowView: View {
    let user: UserProfile
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                AvatarView(url: user.avatarURL, size: 40, name: user.displayName)
                VStack(alignment: .leading, spacing: 3) {
                    Text(user.displayName)
                        .font(.geist(16, .semibold, relativeTo: .headline))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Text("@\(user.username)")
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
