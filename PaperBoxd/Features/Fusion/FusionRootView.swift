import Combine
import SwiftUI

/// How a Fusion gets opened: an invite link (universal link or
/// paperboxd://fusion/<token>), or an existing Fusion from the profile list or
/// the "fused with you" notification.
enum FusionRoute: Identifiable, Equatable {
    case link(token: String)
    case fusion(id: String, introFrom: String?)

    var id: String {
        switch self {
        case .link(let token): return "link-\(token)"
        case .fusion(let id, _): return "fusion-\(id)"
        }
    }

    /// Accepts https://paperboxd.in/fusion/<token> (and www.) or
    /// paperboxd://fusion/<token>.
    static func from(url: URL) -> FusionRoute? {
        let parts: [String]
        if url.scheme == "paperboxd" {
            guard url.host == "fusion" else { return nil }
            parts = url.pathComponents.filter { $0 != "/" }
        } else if ["paperboxd.in", "www.paperboxd.in"].contains(url.host ?? "") {
            let p = url.pathComponents.filter { $0 != "/" }
            guard p.first == "fusion" else { return nil }
            parts = Array(p.dropFirst())
        } else {
            return nil
        }
        guard let token = parts.first, token.count == 12, token.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return .link(token: token.lowercased())
    }
}

// MARK: - Model

@MainActor
final class FusionFlowModel: ObservableObject {
    enum Step {
        case loading
        case join(inviter: FusionPerson)
        case analyzing(them: String?)
        case joined(id: String, them: String)
        case story(FusionStory, start: Int)
        case explore(FusionStory)
        case lowData
        case own(token: String)
        case used(inviter: String)
        case expired(inviter: String)
        case unavailable
        case gone
        case failed
    }

    @Published var step: Step = .loading
    @Published var isFusing = false
    @Published var toast: String?

    let route: FusionRoute
    let user: User

    init(route: FusionRoute, user: User) {
        self.route = route
        self.user = user
    }

    func start() async {
        switch route {
        case .link(let token):
            await preview(token)
        case .fusion(let id, let intro):
            if let intro {
                step = .joined(id: id, them: intro)
            } else {
                await build(id, them: nil)
            }
        }
    }

    func retry() async {
        step = .loading
        await start()
    }

    func preview(_ token: String) async {
        do {
            let p: FusionInvitePreview = try await APIClient.shared.request(
                path: Endpoints.fusionInvite(token), requiresAuth: true
            )
            let name = p.inviter?.first ?? "your friend"
            switch p.status {
            case .valid:
                if let inviter = p.inviter { step = .join(inviter: inviter) } else { step = .unavailable }
            case .joined:
                if let id = p.fusionID { await build(id, them: p.inviter?.first) } else { step = .unavailable }
            case .own: step = .own(token: token)
            case .used: step = .used(inviter: name)
            case .expired: step = .expired(inviter: name)
            case .unavailable: step = .unavailable
            }
        } catch is CancellationError {
        } catch {
            step = .failed
        }
    }

    func fuse(token: String, inviter: FusionPerson) async {
        guard !isFusing else { return }
        isFusing = true
        defer { isFusing = false }
        do {
            let r: FusionAcceptResponse = try await APIClient.shared.request(
                path: Endpoints.acceptFusionInvite(token), method: .post, requiresAuth: true
            )
            await build(r.fusionID, them: inviter.first)
        } catch APIError.transport {
            toast = "Couldn't reach Paperboxd. Try again."
        } catch {
            // The 409 carries the link's state; the preview names it the same way.
            await preview(token)
        }
    }

    /// Shows Building while the story is fetched (the first open builds it
    /// server-side), held at least 2 s so the steps can tick and it never flashes.
    func build(_ id: String, them: String?) async {
        step = .analyzing(them: them)
        let started = Date()
        let result: Result<FusionStory, Error>
        do {
            result = .success(try await APIClient.shared.request(path: Endpoints.fusion(id), requiresAuth: true))
        } catch {
            result = .failure(error)
        }
        let wait = FusionAnalyzingView.minimum - Date().timeIntervalSince(started)
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }

        switch result {
        case .success(let s):
            step = s.lowData ? .lowData : .story(s, start: 0)
        case .failure(APIError.notFound):
            step = .gone
        case .failure:
            step = .failed
        }
    }

    func addToTBR(_ books: [FusionBook]) {
        guard let username = user.username, !books.isEmpty else { return }
        Task {
            var added = 0
            for b in books {
                let ok = (try? await APIClient.shared.request(
                    path: Endpoints.addToBookshelf(username: username),
                    method: .post,
                    body: ["book_id": b.id, "status": "to-read"],
                    requiresAuth: true
                ) as Empty) != nil
                if ok { added += 1 }
            }
            switch added {
            case 0: toast = "Couldn't add. Try again."
            case 1: toast = books.count == 1 ? "\(books[0].title) added to your TBR" : "1 book added to your TBR"
            default: toast = "\(added) books added to your TBR"
            }
        }
    }
}

// MARK: - Root

struct FusionRootView: View {
    @StateObject private var model: FusionFlowModel
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    /// "Settle this in chat": the chat with them, a first line drafted.
    @State private var chat: ChatDraft?

    private struct ChatDraft: Identifiable {
        let id = UUID()
        let username: String
        let text: String
    }

    init(route: FusionRoute, user: User) {
        _model = StateObject(wrappedValue: FusionFlowModel(route: route, user: user))
    }

    private var actions: FusionActions {
        FusionActions(
            toast: { model.toast = $0 },
            explore: {
                if case .story(let s, _) = model.step { withAnimation(.cwOut()) { model.step = .explore(s) } }
            },
            addToTBR: { model.addToTBR($0) },
            chat: { text in
                if case .story(let s, _) = model.step { chat = ChatDraft(username: s.them.username, text: text) }
            }
        )
    }

    var body: some View {
        content
            .transition(.opacity)
            .animation(.cwOut(), value: stepKey)
            .cwToast($model.toast)
            .task { await model.start() }
            .fullScreenCover(item: $chat) { MessagesStack(root: .chat(username: $0.username, draft: $0.text), viewer: model.user) }
    }

    /// Changes with the screen, so each step crossfades in.
    private var stepKey: String {
        switch model.step {
        case .loading: "loading"
        case .join: "join"
        case .analyzing: "analyzing"
        case .joined: "joined"
        case .story: "story"
        case .explore: "explore"
        case .lowData: "low"
        case .own: "own"
        case .used: "used"
        case .expired: "expired"
        case .unavailable: "unavailable"
        case .gone: "gone"
        case .failed: "failed"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .loading:
            ZStack { Color.paper.ignoresSafeArea(); PBSpinner() }
        case .join(let inviter):
            if case .link(let token) = model.route {
                FusionJoinView(inviter: inviter, isFusing: model.isFusing,
                               onFuse: { Task { await model.fuse(token: token, inviter: inviter) } },
                               onNotNow: close)
            }
        case .analyzing:
            FusionAnalyzingView()
        case .joined(let id, let them):
            FusionJoinedView(me: model.user, them: them, onPlay: { Task { await model.build(id, them: them) } }, onClose: close)
        case .story(let s, let start):
            FusionStoryPlayer(story: s, actions: actions, start: start, isPaused: chat != nil, onClose: close)
        case .explore(let s):
            FusionExploreView(story: s, actions: actions) {
                withAnimation(.cwOut()) { model.step = .story(s, start: FusionChapter.all(for: s).count - 1) }
            }
        case .lowData:
            FusionStateView(label: "Not enough yet", title: "We need a little more reading history.",
                            message: "Once you have both rated a few books, Fusion can compare your tastes properly. Anything less would be a guess with a number on it.",
                            showsMark: true, onClose: close)
        case .own(let token):
            FusionStateView(label: "Own invite", title: "This is your own invite.",
                            message: "A Fusion needs two readers. Send this link to someone else.",
                            share: URL(string: "https://paperboxd.in/fusion/\(token)"), onClose: close)
        case .used(let inviter):
            FusionStateView(label: "Used", title: "Someone already used this invite.",
                            message: "Each link makes one Fusion with one reader. Ask \(inviter) for a link of your own.", onClose: close)
        case .expired(let inviter):
            FusionStateView(label: "Expired", title: "This invite has expired.",
                            message: "Fusion links last seven days. Ask \(inviter) to send a new one.", onClose: close)
        case .unavailable:
            FusionStateView(label: "Unavailable", title: "This invite is no longer available.",
                            message: "It may have been cancelled. Nothing was shared.", onClose: close)
        case .gone:
            FusionStateView(label: "Gone", title: "This Fusion is no longer available.",
                            message: "One of you removed it, or this reader's account is no longer visible to you.", onClose: close)
        case .failed:
            FusionStateView(label: "Failed", title: "We couldn't build this Fusion right now.",
                            message: "Both taste profiles are intact. We just couldn't put them together. Nothing was lost.",
                            retry: { Task { await model.retry() } }, onClose: close)
        }
    }

    private func close() {
        appState.fusionRoute = nil
        dismiss()
    }
}

// MARK: - Shared screen shape

/// A paper screen: an optional glass close at the top right, the content, and
/// the actions pinned at the foot (`.ob-acts`).
private struct FusionScreen<Content: View, Actions: View>: View {
    var onClose: (() -> Void)? = nil
    var top: CGFloat = 30
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 10) { content }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, CW.gutter)
                .padding(.top, top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ink)
                            .frame(width: 44, height: 44).cwGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) { actions }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(Color.paper)
        }
        .background(Color.paper.ignoresSafeArea())
    }
}

// MARK: - Join (board F1)

/// What the friend receives: the inviter's ink, a dashed space for theirs, and ??%.
struct FusionJoinView: View {
    let inviter: FusionPerson
    let isFusing: Bool
    let onFuse: () -> Void
    let onNotNow: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let g = StoryGround.paper
        VStack(spacing: 0) {
            StoryHead(label: "Paperboxd Fusion · invite", name: "invite", onClose: onNotNow)
            ScrollView {
                VStack(spacing: 0) {
                    inks
                    FitText(text: "??%", max: 120, alignment: .center).padding(.top, 26)
                    Text("\(inviter.first) wants to see where your shelves meet.")
                        .storyDisplay(34).multilineTextAlignment(.center).padding(.top, 22)
                    // ponytail: the board's one line, plus what Fusing actually shows them.
                    Text("Your ink is the blue one. One link, one reader, seven days. \(inviter.first) sees your ratings on books you have both read; your notes stay private.")
                        .storyLine(16).opacity(0.75).multilineTextAlignment(.center).padding(.top, 12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 6) {
                Button(isFusing ? "Fusing…" : "Fuse with \(inviter.first)", action: onFuse)
                    .buttonStyle(StoryButtonStyle(ground: g))
                    .disabled(isFusing)
                Button("Not now", action: onNotNow)
                    .font(.geist(15, .semibold))
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .background(g.bg.ignoresSafeArea())
        .foregroundStyle(g.fg)
        .environment(\.colorScheme, .light)
    }

    /// The inviter's pink disc, and a dashed blue one that waits beside it.
    private var inks: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let wait = reduceMotion ? 0 : -5 + 5 * cos(t * 2 * .pi / 2.6)
            let them = StoryInk.them.bright
            ZStack(alignment: .topLeading) {
                Circle().fill(StoryInk.you.bright).frame(width: 220, height: 220)
                Circle().strokeBorder(them, style: StrokeStyle(lineWidth: 2.5, dash: [9, 7]))
                    .frame(width: 220, height: 220)
                    .offset(x: 120 + wait)
                InkFace(person: inviter, tint: StoryInk.youTint, size: 46)
                    .padding(3).background(StoryGround.paper.bg, in: Circle())
                    .offset(x: -9, y: 84)
                Text("?")
                    .font(.geist(20, .bold)).foregroundStyle(them)
                    .frame(width: 46, height: 46)
                    .background(StoryGround.paper.bg, in: Circle())
                    .overlay(Circle().strokeBorder(them, lineWidth: 2))
                    .padding(3).background(StoryGround.paper.bg, in: Circle())
                    .offset(x: 297 + wait, y: 84)
            }
            .frame(width: 340, height: 220, alignment: .topLeading)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Building (03)

/// The two shelves slide together while five steps tick. The server builds
/// in one call, so the steps tick on a clock and the last waits for it.
struct FusionAnalyzingView: View {
    static let minimum: Double = 2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var done = 0

    private let steps = [
        "Reading two shelves",
        "Comparing the books you have both read",
        "Weighing how you rated them",
        "Measuring nine taste axes",
        "Finding books neither of you has read",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Fusion").cw(.label).foregroundStyle(Color.muted)
            Text("Building your Fusion").cw(.title1).foregroundStyle(Color.ink)
            shelves.frame(height: 200).padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, text in
                    HStack(spacing: 12) {
                        dot(i)
                        Text(text).font(.geist(15, relativeTo: .callout))
                            .foregroundStyle(i <= done ? Color.ink : Color.muted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(i < done ? "Done" : i == done ? "In progress" : "")
                }
            }
            Spacer()
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.paper.ignoresSafeArea())
        .task {
            while done < steps.count - 1 {
                try? await Task.sleep(for: .seconds(0.4))
                if Task.isCancelled { return }
                withAnimation(.cwOut(CW.d2)) { done += 1 }
            }
        }
    }

    @ViewBuilder private func dot(_ i: Int) -> some View {
        ZStack {
            if i < done {
                Circle().fill(Color.ink)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.onInk)
            } else if i == done {
                Circle().strokeBorder(Color.ink, lineWidth: 1.5)
                PBSpinner(tint: .ink).scaleEffect(0.75)
            } else {
                Circle().strokeBorder(Color.line2, lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
    }

    /// `.fu-fuse`: two covers easing together and apart (2.4 s, e-io). Still under reduced motion.
    private var shelves: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 1 : (1 - cos(t / 2.4 * .pi)) / 2
            HStack(spacing: -4) {
                cover(0x4A3B5C).rotationEffect(.degrees(-8 + 6 * phase)).offset(x: -30 * (1 - phase))
                cover(0x34506B).rotationEffect(.degrees(8 - 6 * phase)).offset(x: 30 * (1 - phase))
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func cover(_ rgb: UInt32) -> some View {
        RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
            .fill(Color(rgb: rgb))
            .frame(width: 84, height: 126)
            .coverShadow(lifted: true)
    }
}

// MARK: - Joined (04)

struct FusionJoinedView: View {
    let me: User
    let them: String
    let onPlay: () -> Void
    let onClose: () -> Void

    @State private var shown = false

    var body: some View {
        FusionScreen(top: 90) {
            HStack(spacing: -14) {
                AvatarView(url: me.avatarURL, size: 64, name: me.username).padding(3).background(Color.paper, in: Circle())
                AvatarView(url: nil, size: 64, name: them).padding(3).background(Color.paper, in: Circle())
            }
            .accessibilityHidden(true)
            Text("Fusion").cw(.label).foregroundStyle(Color.muted).padding(.top, 10)
            Text("You and \(them)").cw(.title1).foregroundStyle(Color.ink)
            Text("Your Fusion is built. One number, where you agree and split, and a book neither of you has read.")
                .cw(.callout).foregroundStyle(Color.ink2)
        } actions: {
            Button(action: onPlay) { Label("Play your Fusion", systemImage: "play.fill") }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            CWLinkButton("Close", action: onClose)
        }
        .onAppear { shown = true }
        .sensoryFeedback(.success, trigger: shown)
    }
}

// MARK: - Low data and the six link states (17, 18)

/// Label, title, one line, one button. Close sits at the top when the button
/// does something else.
struct FusionStateView: View {
    let label: String
    let title: String
    let message: String
    var showsMark = false
    var share: URL? = nil
    var retry: (() -> Void)? = nil
    let onClose: () -> Void

    var body: some View {
        FusionScreen(onClose: share != nil || retry != nil ? onClose : nil, top: 110) {
            if showsMark {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 22)).foregroundStyle(Color.ink)
                    .frame(width: 52, height: 52)
                    .background(Color.surface2, in: Circle())
                    .accessibilityHidden(true)
            }
            Text(label).cw(.label).foregroundStyle(Color.muted)
            Text(title).cw(.title2).foregroundStyle(Color.ink)
            Text(message).cw(.callout).foregroundStyle(Color.ink2)
        } actions: {
            if let share {
                ShareLink(item: share, message: Text("Fuse with me on Paperboxd")) {
                    Label("Share link", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            } else if let retry {
                Button("Try again", action: retry).buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            } else {
                Button("Close", action: onClose).buttonStyle(CWButtonStyle(kind: .line, fullWidth: true))
            }
        }
    }
}

#if DEBUG
#Preview("Fusion — join") {
    FusionJoinView(inviter: PreviewData.fusionStory.them, isFusing: false, onFuse: {}, onNotNow: {})
}

#Preview("Fusion — building") {
    FusionAnalyzingView()
}

#Preview("Fusion — joined") {
    FusionJoinedView(me: PreviewData.user, them: "Alex", onPlay: {}, onClose: {})
}
#endif
