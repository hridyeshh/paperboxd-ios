import Foundation

/// Path constants for every endpoint the Phase 1 client touches. Keeping these
/// stringly-typed in one file makes future MOBILE_API.md churn easy to track.
enum Endpoints {
    // Connectivity
    static let health = "/api/health"

    // Mobile auth (long-lived tokens, no cookies)
    static let mobileLogin     = "/api/mobile/auth/login"
    static let mobileRegister  = "/api/mobile/auth/register"
    static let mobileOTPSend   = "/api/mobile/auth/otp/send"
    static let mobileOTPVerify = "/api/mobile/auth/otp/verify"
    static let mobileGoogle    = "/api/mobile/auth/google"
    static let mobileApple     = "/api/mobile/auth/apple"
    static let mobileRefresh   = "/api/mobile/auth/refresh"

    // Authenticated mobile user endpoints
    static let mobileUpdateMe  = "/api/mobile/users/me"
    static let deleteMe        = "/api/v1/users/me"   // DELETE — soft-deletes account

    // Onboarding (web v1 routes — accept the mobile bearer token)
    static let saveOnboarding     = "/api/v1/users/me/onboarding"
    static let suggestedUsers     = "/api/v1/users/suggested"
    static let dailyOpen          = "/api/v1/users/me/daily-open"
    static let avatarUpload       = "/api/v1/users/me/avatar/upload"
    static let bannerUpload       = "/api/v1/users/me/banner/upload"
    static let recommendationsHome = "/api/v1/recommendations/home"
    /// The modular home. tz is the reader's IANA zone, for the greeting.
    static func recommendationsFeed(timeZone: String) -> String {
        var comps = URLComponents(string: "/api/v1/recommendations/feed")!
        comps.queryItems = [URLQueryItem(name: "tz", value: timeZone)]
        return comps.string ?? "/api/v1/recommendations/feed"
    }
    static let scanAnalyze        = "/api/v1/scan/analyze"

    /// Monthly Wrapped. `month` is YYYY-MM (defaults to the current month) and
    /// `tz` is an IANA zone so the day/hour buckets match the reader's clock.
    static func wrapped(month: String?, timeZone: String) -> String {
        var items = [URLQueryItem(name: "tz", value: timeZone)]
        if let month { items.append(URLQueryItem(name: "month", value: month)) }
        var comps = URLComponents(string: "/api/v1/users/me/wrapped")!
        comps.queryItems = items
        return comps.string ?? "/api/v1/users/me/wrapped"
    }

    static func addToBookshelf(username: String) -> String {
        "/api/v1/users/\(username)/bookshelf"
    }

    // Fusion — one-time invite links and the two-reader story.
    static let fusions       = "/api/v1/fusions"
    static let fusionInvites = "/api/v1/fusions/invites"
    static func fusionInvite(_ token: String) -> String { "/api/v1/fusions/invites/\(token)" }
    static func acceptFusionInvite(_ token: String) -> String { "/api/v1/fusions/invites/\(token)/accept" }
    static func fusion(_ id: String) -> String { "/api/v1/fusions/\(id)" }

    // Messages (DMs). No push yet: a chat polls ?after=<last id>.
    static let messages      = "/api/v1/messages"
    static let conversations = "/api/v1/conversations"
    static let inboxBadge    = "/api/v1/conversations/badge"
    static func message(_ id: Int64) -> String { "/api/v1/messages/\(id)" }
    static func conversation(_ id: String) -> String { "/api/v1/conversations/\(id)" }
    static func conversationWith(_ username: String) -> String { "/api/v1/conversations/with/\(username)" }

    static func removeFromBookshelf(username: String, bookId: String) -> String {
        "/api/v1/users/\(username)/bookshelf/\(bookId)"
    }

    static func bookStatus(username: String, bookId: String) -> String {
        "/api/v1/users/\(username)/bookshelf/\(bookId)/status"
    }

    /// PATCH — sets rating (1–5, 0 clears) and/or review text on a shelved book.
    static func updateBookshelfRating(username: String, bookId: String) -> String {
        "/api/v1/users/\(username)/bookshelf/\(bookId)"
    }

    // Authors — the same two endpoints the web author page uses.
    static func authorInfo(name: String) -> String {
        var comps = URLComponents(string: "/api/v1/authors/info")!
        comps.queryItems = [URLQueryItem(name: "name", value: name)]
        return comps.string ?? "/api/v1/authors/info"
    }

    static func booksByAuthor(name: String, limit: Int = 30) -> String {
        var comps = URLComponents(string: "/api/v1/books/by-author")!
        comps.queryItems = [
            URLQueryItem(name: "author", value: name),
            URLQueryItem(name: "page_size", value: String(limit)),
        ]
        return comps.string ?? "/api/v1/books/by-author"
    }

    // Books
    static func book(_ id: String) -> String { "/api/v1/books/\(id)" }
    static func likeBook(_ id: String) -> String { "/api/v1/books/\(id)/like" }
    static func similarBooks(_ id: String) -> String { "/api/v1/recommendations/similar/\(id)" }
    static func bookFriendsReading(_ id: String) -> String { "/api/v1/books/\(id)/friends-reading" }
    /// Paperboxd's own reader stats for a book (rating, reads, TBR).
    static func bookSocial(_ id: String) -> String { "/api/v1/books/\(id)/social" }
    static func bookReviews(_ id: String) -> String { "/api/v1/books/\(id)/reviews" }
    static func bookReviewsByFriends(_ id: String) -> String { "/api/v1/books/\(id)/reviews/friends" }
    static func readingProgress(username: String, bookId: String) -> String {
        "/api/v1/users/\(username)/bookshelf/\(bookId)/progress"
    }

    // Profile
    static func profile(username: String) -> String { "/api/v1/users/\(username)" }

    // Private profiles
    static let visibility     = "/api/v1/users/me/visibility"
    static let followRequests = "/api/v1/users/me/follow-requests"
    static func followRequest(username: String) -> String {
        "/api/v1/users/me/follow-requests/\(username)"
    }
    static func followers(username: String) -> String { "/api/v1/users/\(username)/followers" }
    static func following(username: String) -> String { "/api/v1/users/\(username)/following" }
    static func follow(username: String) -> String { "/api/v1/users/\(username)/follow" }
    static func block(username: String) -> String { "/api/v1/users/\(username)/block" }
    static let reports = "/api/v1/reports"
    static func userBookshelf(username: String) -> String { "/api/v1/users/\(username)/bookshelf" }
    static func userFavorites(username: String) -> String { "/api/v1/users/\(username)/favorites" }
    static func userLikes(username: String) -> String { "/api/v1/users/\(username)/likes" }
    static func userTBR(username: String) -> String { "/api/v1/users/\(username)/tbr" }
    static func userDNF(username: String) -> String { "/api/v1/users/\(username)/dnf" }
    static func userStreak(username: String) -> String { "/api/v1/users/\(username)/streak" }
    static func userLists(username: String) -> String { "/api/v1/users/\(username)/lists" }
    static func listDetail(username: String, listId: String) -> String { "/api/v1/users/\(username)/lists/\(listId)" }
    static func listBooks(username: String, listId: String) -> String { "/api/v1/users/\(username)/lists/\(listId)/books" }
    static func listBook(username: String, listId: String, bookId: String) -> String { "/api/v1/users/\(username)/lists/\(listId)/books/\(bookId)" }
    static func userThoughts(username: String) -> String { "/api/v1/users/\(username)/thoughts" }
    static func userReading(username: String) -> String { "/api/v1/users/\(username)/reading" }
    static func readingToday(username: String) -> String { "/api/v1/users/\(username)/reading/today" }
    static func lastLoggedBook(username: String) -> String { "/api/v1/users/\(username)/reading/last" }
    static func readingActivity(username: String, year: Int) -> String { "/api/v1/users/\(username)/reading/activity?year=\(year)" }

    // Books — trending wall feed (already exists; surfacing in iOS)
    static let publicBooks = "/api/v1/books/public"
    static let latestBooks = "/api/v1/books/latest"
    static let randomBooks = "/api/v1/books/random"

    // Activities
    static let followingActivities = "/api/v1/activities/following"
    /// Public community snapshot: trending books + public activity. No auth.
    static let community = "/api/v1/community"

    // Search
    static let searchBooks = "/api/v1/books/search"
    static let searchUsers = "/api/v1/users/search"

    // Leaderboard
    static let globalLeaderboard = "/api/v1/leaderboard/global"
    static let friendsLeaderboard = "/api/v1/leaderboard/friends"
    static let myLeaderboardStats = "/api/v1/users/me/leaderboard-stats"
    static func leaderboardDimension(_ dimension: String) -> String {
        "/api/v1/leaderboard/dimension/\(dimension)"
    }

    // Events
    static let events = "/api/v1/events"

    // Thoughts. `username` is the thought's author — the thread GET sits
    // behind the author's profile-privacy gate.
    static func thought(username: String, thoughtId: String) -> String {
        "/api/v1/users/\(username)/thoughts/\(thoughtId)"
    }
    static func thoughtLike(username: String, thoughtId: String) -> String {
        thought(username: username, thoughtId: thoughtId) + "/like"
    }
    static func thoughtRepost(username: String, thoughtId: String) -> String {
        thought(username: username, thoughtId: thoughtId) + "/repost"
    }
    static func thoughtThread(username: String, thoughtId: String) -> String {
        thought(username: username, thoughtId: thoughtId) + "/thread"
    }

    // Password reset. The Go backend's /api/v1/auth/forgot-password only mints a
    // token and returns it to the caller — it does NOT send the email. The email
    // (via Resend) is sent by the Next.js web proxy, so hit that absolute URL
    // instead. URL(string:relativeTo:) ignores the backend base for an absolute
    // string, so this one endpoint bypasses Config.backendURL.
    static let forgotPassword  = "https://paperboxd.in/api/auth/forgot-password"

    // Username availability (uses existing web v1 route — no mobile twin yet)
    static func checkUsername(_ username: String) -> String {
        var c = URLComponents(string: "/api/v1/auth/check-username")!
        c.queryItems = [URLQueryItem(name: "username", value: username)]
        return c.string ?? "/api/v1/auth/check-username"
    }
}
