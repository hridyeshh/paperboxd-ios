import Combine
import SwiftUI
import Foundation

/// Vibe search moved out of here — it lives in Ask Jazy now (`Features/Jazy`).
enum SearchType: String, CaseIterable {
    case books = "Books"
    case readers = "Readers"
}

/// Explore's idle shelves: the web's chip keys that the app already has data
/// for. Discover is the random wall, paged without end.
enum ExploreShelf: String, CaseIterable {
    case forYou, trending, rising, mostTBR, hiddenGems, discover

    var label: String {
        switch self {
        case .forYou: "For you"
        case .trending: "Trending"
        case .rising: "Rising"
        case .mostTBR: "Most added to TBR"
        case .hiddenGems: "Hidden gems"
        case .discover: "Discover"
        }
    }

    /// The web's blurb (`components/ui/home/shelves.ts`); For you uses the board's line.
    var title: String {
        switch self {
        case .forYou: "Picked from your reading."
        case .trending: "Most shelved across Paperboxd in the last 7 days."
        case .rising: "Picking up speed faster than they were last week."
        case .mostTBR: "What readers are planning to get to."
        case .hiddenGems: "Loved by the few readers who have found them."
        case .discover: "New arrivals and reader favourites."
        }
    }
}

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var searchType: SearchType = .books
    @Published var books: [Book] = []
    @Published var users: [UserProfile] = []
    @Published var isSearching = false
    @Published var errorMessage: String?
    @Published var toastMessage: String?
    /// Books quick-added from a result row this session; the row shows a check.
    @Published var addedIDs: Set<String> = []

    @Published var wallBooks: [Book] = []
    @Published var isLoadingWall = false
    @Published var isLoadingMoreWall = false
    private var wallPage = 1
    private var wallHasMore = true

    // "For you" shelf — same payload the home feed uses.
    @Published var recommendations: [RecommendationItem] = []
    private var recommendationsLoaded = false

    /// Trending, Rising, Most added to TBR and Hidden gems, from /community.
    @Published var community: [ExploreShelf: [RecommendationItem]] = [:]
    private var communityLoaded = false
    /// Nil until the first shelf with books is known.
    @Published var shelf: ExploreShelf?
    /// Usernames with a follow request in flight.
    @Published var following: Set<String> = []

    @Published var recentSearches: [String] = []
    private let historyKey = "pb_search_history"

    private var searchTask: Task<Void, Never>?

    init() {
        recentSearches = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    }

    func addToHistory(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        recentSearches.removeAll { $0 == t }
        recentSearches.insert(t, at: 0)
        if recentSearches.count > 10 { recentSearches = Array(recentSearches.prefix(10)) }
        UserDefaults.standard.set(recentSearches, forKey: historyKey)
    }

    func removeFromHistory(_ term: String) {
        recentSearches.removeAll { $0 == term }
        UserDefaults.standard.set(recentSearches, forKey: historyKey)
    }

    func clearHistory() {
        recentSearches = []
        UserDefaults.standard.removeObject(forKey: historyKey)
    }

    /// Results show from three letters (or after Return); shorter is idle.
    var showsResults: Bool { submitted || trimmedQuery.count >= 3 }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Return was pressed for the current text.
    @Published private(set) var submitted = false

    /// Recent searches that continue what's typed, from two letters.
    var suggestions: [String] {
        let q = trimmedQuery.lowercased()
        guard q.count >= 2 else { return [] }
        return recentSearches.filter { $0.lowercased().hasPrefix(q) && $0.lowercased() != q }
    }

    func onQueryChanged() {
        searchTask?.cancel()
        submitted = false
        let q = trimmedQuery
        guard q.count >= 3 else {
            books = []; users = []; errorMessage = nil; isSearching = false
            return
        }
        // Skeleton from the first keystroke, so the debounce window doesn't flash
        // "Nothing found" before the request has even been sent.
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await search(query: q)
        }
    }

    /// Return runs the search whatever its length.
    func submit() {
        let q = trimmedQuery
        guard !q.isEmpty else { return }
        searchTask?.cancel()
        submitted = true
        isSearching = true
        searchTask = Task { await search(query: q) }
    }

    func toggleFollow(_ user: UserProfile) async {
        guard !following.contains(user.username) else { return }
        following.insert(user.username)
        defer { following.remove(user.username) }
        let on = (user.isFollowing ?? false) || (user.hasRequested ?? false)
        do {
            let resp: FollowResponse = try await APIClient.shared.request(
                path: Endpoints.follow(username: user.username),
                method: on ? .delete : .post,
                requiresAuth: true
            )
            if let i = users.firstIndex(where: { $0.id == user.id }) {
                users[i].isFollowing = resp.isFollowing
                users[i].hasRequested = resp.hasRequested ?? false
            }
        } catch {
            toastMessage = (error as? APIError)?.errorDescription ?? "Couldn't follow — try again"
        }
    }

    func onTypeChanged() {
        searchTask?.cancel()
        books = []; users = []; errorMessage = nil
        let q = trimmedQuery
        guard showsResults, !q.isEmpty else { return }
        isSearching = true
        searchTask = Task {
            guard !Task.isCancelled else { return }
            await search(query: q)
        }
    }

    private func search(query: String) async {
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        switch searchType {
        case .books:
            let result = (try? await searchBooks(query)) ?? []
            books = result
            if !result.isEmpty { addToHistory(query) }
        case .readers:
            let result = (try? await searchUsers(query)) ?? []
            users = result
            if !result.isEmpty { addToHistory(query) }
        }
    }

    /// Plus button on a result row: straight to TBR. The backend resolves
    /// whatever id the result carries (UUID, Google volume id, ISBN).
    func addToTBR(_ book: Book, username: String?) async {
        guard let username else { toastMessage = "Sign in to save books"; return }
        guard !addedIDs.contains(book.id) else { return }
        do {
            let _: Empty = try await APIClient.shared.request(
                path: Endpoints.addToBookshelf(username: username),
                method: .post,
                body: ["book_id": book.id, "status": BookshelfStatus.toRead.rawValue],
                requiresAuth: true
            )
            addedIDs.insert(book.id)
            toastMessage = "Added to your TBR"
        } catch {
            toastMessage = (error as? APIError)?.errorDescription ?? "Couldn't add — try again"
        }
    }

    private func searchBooks(_ q: String) async throws -> [Book] {
        var comps = URLComponents(string: Endpoints.searchBooks)!
        comps.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "page_size", value: "20")]
        let resp: BookListResponse = try await APIClient.shared.request(
            path: comps.string ?? Endpoints.searchBooks,
            method: .get,
            requiresAuth: false
        )
        return resp.items
    }

    private func searchUsers(_ q: String) async throws -> [UserProfile] {
        var comps = URLComponents(string: Endpoints.searchUsers)!
        comps.queryItems = [URLQueryItem(name: "query", value: q), URLQueryItem(name: "page_size", value: "20")]
        let resp: UserListResponse = try await APIClient.shared.request(
            path: comps.string ?? Endpoints.searchUsers,
            method: .get,
            requiresAuth: true
        )
        return resp.users
    }

    func loadWallIfNeeded() async {
        guard wallBooks.isEmpty, !isLoadingWall else { return }
        isLoadingWall = true
        defer { isLoadingWall = false }
        let items = await fetchRandomWall()
        wallBooks = items
        wallHasMore = !items.isEmpty
    }

    func loadMoreWall() async {
        guard wallHasMore, !isLoadingMoreWall, !isLoadingWall else { return }
        isLoadingMoreWall = true
        defer { isLoadingMoreWall = false }
        let items = await fetchRandomWall()
        // Random slices can repeat books, so append only ones we don't have yet.
        var seen = Set(wallBooks.map { $0.id })
        let fresh = items.filter { seen.insert($0.id).inserted }
        wallBooks.append(contentsOf: fresh)
        // Keep the feed unlimited as long as the endpoint keeps returning books.
        wallHasMore = !items.isEmpty
    }

    func shuffleWall() async {
        guard !isLoadingWall else { return }
        isLoadingWall = true
        defer { isLoadingWall = false }
        let items = await fetchRandomWall()
        if !items.isEmpty {
            wallBooks = items
            wallHasMore = true
        }
    }

    /// `/books/random` returns a fresh `ORDER BY RANDOM()` slice server-side.
    /// The `_` cache-buster stops URLSession from replaying a cached response,
    /// so every refresh / page actually varies.
    private func fetchRandomWall() async -> [Book] {
        let bust = Int(Date().timeIntervalSince1970 * 1000)
        let resp: BookListResponse? = try? await APIClient.shared.request(
            path: Endpoints.randomBooks + "?page_size=24&_=\(bust)",
            method: .get,
            requiresAuth: false
        )
        return resp?.items ?? []
    }

    /// The idle shelves, once per session: recommendations and /community,
    /// both endpoints Home already uses. Picks the first shelf with books.
    func loadShelvesIfNeeded() async {
        guard !recommendationsLoaded || !communityLoaded else { return }
        recommendationsLoaded = true
        communityLoaded = true
        async let recs: HomeRecommendationsResponse? = try? await APIClient.shared.request(
            path: Endpoints.recommendationsHome, method: .get, requiresAuth: true
        )
        async let comm: CommunityResponse? = try? await APIClient.shared.request(
            path: Endpoints.community, method: .get, requiresAuth: false
        )
        recommendations = await recs?.recommendations ?? []
        if let c = await comm {
            func items(_ entries: [CommunityShelfBook]) -> [RecommendationItem] { entries.map { Self.item($0.book) } }
            community = [.trending: c.trendingBooks.map(Self.item), .rising: items(c.rising),
                         .mostTBR: items(c.mostTBR), .hiddenGems: items(c.hiddenGems)]
        }
        if shelf == nil { shelf = availableShelves.first }
    }

    /// Chips for shelves that have books; Discover always.
    var availableShelves: [ExploreShelf] {
        ExploreShelf.allCases.filter { $0 == .discover || !items(for: $0).isEmpty }
    }

    func items(for shelf: ExploreShelf) -> [RecommendationItem] {
        switch shelf {
        case .forYou: recommendations
        case .discover: wallBooks.map(Self.item)
        default: community[shelf] ?? []
        }
    }

    static func item(_ b: Book) -> RecommendationItem {
        RecommendationItem(id: b.id, title: b.title, authors: b.authors, coverURL: b.coverURL,
                           categories: b.categories, similarityScore: nil, reason: nil, reasonType: nil)
    }
}

struct BookListResponse: Decodable {
    let items: [Book]
    let totalItems: Int
    let page: Int?
    let pageSize: Int?
    let pagination: PaginationMeta?

    enum CodingKeys: String, CodingKey {
        case items
        case totalItems
        case page
        case pageSize
        case pagination
    }
}
