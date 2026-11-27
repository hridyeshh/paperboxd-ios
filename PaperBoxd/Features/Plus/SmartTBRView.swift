import SwiftUI

/// Smart TBR — "what should I read next?", answered from the reader's own
/// TBR. Plus feature, in the Jazy kit. Mirrors `service.SmartTBR`.
struct SmartTBRItem: Decodable, Identifiable {
    let id: String
    let title: String
    let authors: [String]
    let coverURL: String?
    let reason: String?
    let confidence: String?
    let bucket: String
    let daysOnShelf: Int
    let pageCount: Int?
    let lines: [String]

    enum CodingKeys: String, CodingKey {
        case id, title, authors, reason, confidence, bucket, lines
        case coverURL = "cover_url"
        case daysOnShelf = "days_on_shelf"
        case pageCount = "page_count"
    }
}

struct SmartTBRResponse: Decodable {
    let next: SmartTBRItem?
    let queue: [SmartTBRItem]
    let buckets: [String: [SmartTBRItem]]
    let total: Int
}

enum SmartTBRService {
    static func load() async throws -> SmartTBRResponse {
        try await APIClient.shared.request(path: "/api/v1/users/me/tbr/smart", method: .get, requiresAuth: true)
    }
    static func keep(bookID: String) async {
        let _: Empty? = try? await APIClient.shared.request(
            path: "/api/v1/users/me/tbr/smart/\(bookID)/keep", method: .post, requiresAuth: true)
    }
    static func remove(username: String, bookID: String) async {
        let _: Empty? = try? await APIClient.shared.request(
            path: Endpoints.removeFromBookshelf(username: username, bookId: bookID), method: .delete, requiresAuth: true)
    }
    static func startReading(username: String, bookID: String) async {
        let _: Empty? = try? await APIClient.shared.request(
            path: Endpoints.addToBookshelf(username: username), method: .post,
            body: ["book_id": bookID, "status": "reading"], requiresAuth: true)
    }
}

/// Pushed from your own profile's TBR tab.
struct SmartTBRRoute: Hashable {}

/// AppPlus 05: Jazy orders your own pile — My next 5 with one reason each,
/// then the books untouched for a year. Plus-only: the taste paywall opens
/// when the server says so.
struct SmartTBRView: View {
    let user: User
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openJazy) private var openJazy

    @State private var data: SmartTBRResponse?
    @State private var failed = false
    @State private var showPaywall = false
    @State private var askJazyAfterPaywall = false
    /// Rows answered this session (book id → "Moved to Reading", "Kept", "Removed").
    @State private var settled: [String: String] = [:]
    /// Keep and Remove wait out the Undo window before they're sent.
    @State private var pending: [String: Task<Void, Never>] = [:]

    var body: some View {
        ScrollView {
            if let data {
                if data.total == 0 {
                    CalmState(.empty(title: "Nothing on your TBR yet.",
                                     message: "Add a few books and Jazy will order them."))
                        .padding(.top, 40)
                } else {
                    content(data)
                }
            } else if failed {
                CalmState(.error { failed = false; Task { await load() } })
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 16)
            } else {
                HStack(spacing: 8) {
                    PBSpinner()
                    Text("Reading your shelf").cw(.label).foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle("Smart TBR · Plus")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: settled)
        .sheet(isPresented: $showPaywall, onDismiss: {
            // Jazy's cover can only rise once this sheet is gone.
            if askJazyAfterPaywall { askJazyAfterPaywall = false; openJazy("") }
        }) {
            PlusPaywallView(feature: .taste,
                            onUnlocked: { showPaywall = false; Task { await load() } },
                            onDismiss: { showPaywall = false; dismiss() },
                            onAskJazy: { askJazyAfterPaywall = true; showPaywall = false; Task { await load() } })
        }
        .task {
            // Reruns when a pushed book pops back, so a shelf change shows.
            if data == nil { Analytics.track("premium_feature_viewed", metadata: ["feature": "smart_tbr"]) }
            await load()
        }
    }

    private func load() async {
        do {
            data = try await SmartTBRService.load()
            failed = false
        } catch {
            if case .subscriptionRequired = error as? APIError {
                showPaywall = true
            } else if data == nil {
                failed = true
            }
        }
    }

    // MARK: - Pieces

    @ViewBuilder private func content(_ data: SmartTBRResponse) -> some View {
        let next = data.queue.isEmpty ? (data.next.map { [$0] } ?? []) : data.queue
        let stale = data.buckets["stale"] ?? []
        VStack(alignment: .leading, spacing: 0) {
            if !next.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Top of your shelf").cw(.label).foregroundStyle(Color.muted)
                    Text("Read this next.").cw(.title2).foregroundStyle(Color.ink)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
                .padding(.bottom, 8)
                ForEach(Array(next.enumerated()), id: \.element.id) { i, item in
                    row(item, number: i + 1, why: item.reason ?? item.lines.joined(separator: " · ")) {
                        Button("Start reading") {
                            settled[item.id] = "Moved to Reading"
                            Task { await SmartTBRService.startReading(username: user.username ?? "", bookID: item.id) }
                        }
                        .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                    }
                }
            }
            if !stale.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Still want these?").cw(.label).foregroundStyle(Color.muted)
                    Text("Untouched for a year. Keep, or let them go.").cw(.footnote).foregroundStyle(Color.muted)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 18)
                .padding(.bottom, 6)
                ForEach(Array(stale.enumerated()), id: \.element.id) { i, item in
                    row(item, number: next.count + i + 1, why: item.lines.first ?? "") {
                        Button("Keep") {
                            settle(item.id, "Kept") { await SmartTBRService.keep(bookID: item.id) }
                        }
                        .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                        Button("Remove") {
                            settle(item.id, "Removed") {
                                await SmartTBRService.remove(username: user.username ?? "", bookID: item.id)
                            }
                        }
                        .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                    }
                }
            }
        }
        .padding(.bottom, 24)
    }

    /// `tb-row`: mono number, cover, title, one reason, then the row's
    /// buttons — or what was done, with Undo while it can still be taken back.
    private func row<Actions: View>(_ item: SmartTBRItem, number: Int, why: String,
                                    @ViewBuilder actions: () -> Actions) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(String(format: "%02d", number))
                .font(.geistMono(14, .semibold, relativeTo: .subheadline))
                .foregroundStyle(Color.muted)
                .frame(width: 28, alignment: .leading)
                .accessibilityHidden(true)
            NavigationLink(value: item.id) {
                BookCoverView(url: item.coverURL, width: 56, cornerRadius: CW.coverRadius,
                              title: item.title, author: item.authors.first)
            }
            .buttonStyle(.plain)
            .bookZoomSource(item.id)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink(value: item.id) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink)
                        if !why.isEmpty {
                            Text(why).font(.geist(13, relativeTo: .footnote)).foregroundStyle(Color.ink2)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    if let done = settled[item.id] {
                        Text(done).cw(.label).foregroundStyle(Color.muted)
                        if pending[item.id] != nil {
                            Button("Undo") { undo(item.id) }
                                .buttonStyle(CWButtonStyle(kind: .plain, size: .sm))
                        }
                    } else {
                        actions()
                    }
                }
                .frame(minHeight: 36)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, CW.gutter)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    /// The row reads as done at once; the call goes out when Undo expires.
    private func settle(_ id: String, _ label: String, send: @escaping () async -> Void) {
        settled[id] = label
        pending[id] = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await send()
            pending[id] = nil
        }
    }

    private func undo(_ id: String) {
        pending[id]?.cancel()
        pending[id] = nil
        settled[id] = nil
    }
}
