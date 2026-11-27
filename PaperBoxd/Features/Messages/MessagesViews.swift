import Combine
import PhotosUI
import SwiftUI

// Messages (DMs): inbox, chat, the Shared tab, and attachment cards (AppInbox).
// Android twin: ui/screens/messages/*. No push yet — the chat polls every 4s
// while open and the inbox every 15s.

/// Where Messages is entered: the inbox (the dock's Inbox tab) or straight
/// into a chat (a profile's Message button). Each entry gets its own stack so
/// detail pushes and the Fusion cover work the same from anywhere.
struct MessagesStack: View {
    /// `draft` pre-fills the composer (Fusion's "Settle this in chat").
    enum Root { case inbox, chat(username: String, draft: String = "") }

    let root: Root
    let viewer: User
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var path = NavigationPath()
    @State private var fusionRoute: FusionRoute?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch root {
                case .inbox:
                    InboxView(onOpen: { path.append($0) })
                case .chat(let username, let draft):
                    ChatView(conversationID: nil, username: username, draft: draft, isRoot: true, onBack: { dismiss() }, onOpen: open,
                             onOpenFusionLink: { fusionRoute = .link(token: $0) })
                }
            }
            .navigationDestination(for: MessagesNav.self) { nav in
                switch nav {
                case .requests:
                    InboxView(box: "request", onOpen: { path.append($0) })
                case .chat(let id):
                    ChatView(conversationID: id, username: nil, onBack: { path.removeLast() }, onOpen: open,
                             onOpenFusionLink: { fusionRoute = .link(token: $0) })
                case .book(let id):
                    BookDetailView(bookId: id, user: viewer)
                case .profile(let username):
                    ProfileView(username: username, viewer: viewer).environmentObject(appState)
                case .list(let nav):
                    ListDetailView(nav: nav, viewer: viewer)
                }
            }
        }
        .tint(Color.ink)
        .fullScreenCover(item: $fusionRoute) { FusionRootView(route: $0, user: viewer) }
    }

    private func open(_ att: MessageAttachment) {
        switch att.kind {
        case AttachKind.book: path.append(MessagesNav.book(att.refID))
        case AttachKind.profile: path.append(MessagesNav.profile(att.str("username")))
        case AttachKind.list: path.append(MessagesNav.list(ListNav(listId: att.refID, username: att.str("owner_username"))))
        // No thought screen is addressable by id on iOS; the author's profile holds it.
        case AttachKind.thought: path.append(MessagesNav.profile(att.str("author_username")))
        case AttachKind.fusion: fusionRoute = .fusion(id: att.refID, introFrom: nil)
        default: break
        }
    }
}

enum MessagesNav: Hashable {
    case requests
    case chat(id: String)
    case book(String)
    case profile(String)
    case list(ListNav)
}

// MARK: - Inbox

@MainActor
final class InboxModel: ObservableObject {
    @Published var conversations: [ConversationSummary] = []
    /// Waiting requests, for the one row on top of the inbox.
    @Published var requests: [ConversationSummary] = []
    @Published var loading = true
    @Published var error: String?
    @Published var toast: String?
    @Published var badge = InboxBadge()

    /// "accepted" also loads requests for the row; "request" is the list behind it.
    func load(box: String) async {
        do {
            if box == "request" {
                conversations = try await MessageService.conversations(box: "request").conversations
            } else {
                async let chats = MessageService.conversations(box: "accepted")
                async let waiting = MessageService.conversations(box: "request")
                conversations = try await chats.conversations
                requests = (try? await waiting)?.conversations ?? []
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
        await refreshBadge()
    }

    func refreshBadge() async {
        if let b = try? await MessageService.badge() { badge = b }
    }

    func toggleMute(_ c: ConversationSummary, box: String) async {
        do {
            try await MessageService.setMuted(c.id, !c.muted)
            toast = c.muted ? "Unmuted" : "Muted"
            await load(box: box)
        } catch { toast = error.localizedDescription }
    }

    func delete(_ c: ConversationSummary) async {
        do {
            try await MessageService.clear(c.id)
            conversations.removeAll { $0.id == c.id }
            await refreshBadge()
        } catch { toast = error.localizedDescription }
    }
}

/// AppInbox 01 / 06: requests as one row on top, then conversations with an
/// ink dot for unread; swipe for Mute / Delete. The privacy line closes the list.
struct InboxView: View {
    /// "accepted" (Messages) or "request" (the list behind the Requests row).
    var box = "accepted"
    let onOpen: (MessagesNav) -> Void
    @StateObject private var model = InboxModel()
    @State private var deleting: ConversationSummary?

    private var isRequests: Bool { box == "request" }
    private var isEmpty: Bool { model.conversations.isEmpty && model.requests.isEmpty }

    var body: some View {
        Group {
            if model.loading && isEmpty {
                skeleton
            } else if isEmpty {
                ScrollView { empty }
                    .refreshable { await model.load(box: box) }
                    .minimizesDockOnScroll()
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.paper)
        .navigationTitle(isRequests ? "Requests" : "Messages")
        .navigationBarTitleDisplayMode(isRequests ? .inline : .large)
        .cwToast($model.toast)
        .alert("Delete this chat?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) { if let c = deleting { Task { await model.delete(c) } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It's removed for you only. If they message again, the chat comes back from that message.") }
        .sensoryFeedback(.warning, trigger: deleting != nil) { _, shown in shown }
        .task {
            while !Task.isCancelled {
                await model.load(box: box)
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private var list: some View {
        List {
            if model.error != nil {
                CalmState(.error(retry: { Task { await model.load(box: box) } }))
                    .padding(.horizontal, CW.gutter)
                    .padding(.vertical, 8)
                    .inboxRow()
            }
            if !isRequests && !model.requests.isEmpty { requestsRow.inboxRow() }
            ForEach(model.conversations) { c in
                Button { onOpen(.chat(id: c.id)) } label: { ConversationRow(c: c) }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button { deleting = c } label: { Label("Delete", systemImage: "trash") }
                            .tint(Color.danger)
                        Button { Task { await model.toggleMute(c, box: box) } } label: {
                            Label(c.muted ? "Unmute" : "Mute", systemImage: c.muted ? "bell" : "bell.slash")
                        }
                        .tint(Color.ink2)
                    }
                    .inboxRow()
            }
            if !isRequests {
                MessagesPrivacyNote()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .padding(.bottom, 16)
                    .inboxRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable { await model.load(box: box) }
        .minimizesDockOnScroll()
    }

    /// "Rhea and 1 more want to message you", over the first two faces.
    private var requestsRow: some View {
        let first = model.requests[0].them.displayName.components(separatedBy: " ").first ?? ""
        let more = model.requests.count - 1
        return Button { onOpen(.requests) } label: {
            HStack(spacing: 14) {
                HStack(spacing: -12) {
                    ForEach(model.requests.prefix(2)) { r in
                        AvatarView(url: r.them.avatarURL, size: 36, ringColor: .surface2, ringWidth: 2, name: r.them.displayName)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Requests").cw(.headline).foregroundStyle(Color.ink)
                    Text(more == 0 ? "\(first) wants to message you" : "\(first) and \(more) more want to message you")
                        .cw(.footnote)
                        .foregroundStyle(Color.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                CountBadge(count: model.requests.count)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.muted)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(Color.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, CW.gutter)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var empty: some View {
        if model.error != nil {
            CalmState(.error(retry: { Task { await model.load(box: box) } }))
                .padding(.horizontal, CW.gutter)
                .padding(.top, 24)
        } else {
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .frame(width: 64, height: 96)
                    .overlay(Image(DockTab.inbox.icon).resizable().frame(width: 24, height: 24).foregroundStyle(Color.muted))
                    .accessibilityHidden(true)
                if isRequests {
                    Text("No message requests.").cw(.title3).foregroundStyle(Color.ink)
                } else {
                    Text("No messages yet").cw(.title3).foregroundStyle(Color.ink)
                    Text("Send a book to someone from its Share button, or tap Message on a reader's profile.")
                        .cw(.callout)
                        .foregroundStyle(Color.muted)
                    MessagesPrivacyNote().padding(.top, 18)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 80)
        }
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 14) {
                    Circle().fill(Color.surface2).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(Color.surface2).frame(width: 110, height: 14)
                        Capsule().fill(Color.surface2).frame(width: 200, height: 11)
                    }
                    Spacer()
                }
                .pbShimmer()
                .padding(.horizontal, CW.gutter)
                .frame(minHeight: 72)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading messages")
    }
}

private extension View {
    /// A full-bleed List row on paper: no insets, no separator.
    func inboxRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.paper)
    }
}

/// The web inbox's privacy line (MESSAGES.md): in the empty state and at the
/// end of the list.
struct MessagesPrivacyNote: View {
    var body: some View {
        Text("Messages are stored on Paperboxd's servers and aren't end-to-end encrypted. They're deleted with your account. [Privacy policy](https://paperboxd.in/privacy)")
            .font(.geist(12.5, relativeTo: .caption))
            .foregroundStyle(Color.muted)
            .tint(Color.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 300)
    }
}

private struct ConversationRow: View {
    let c: ConversationSummary
    var body: some View {
        let unread = c.unreadCount > 0
        HStack(spacing: 14) {
            AvatarView(url: c.them.avatarURL, size: 44, name: c.them.displayName)
            VStack(alignment: .leading, spacing: 3) {
                Text(c.them.displayName)
                    .font(.geist(16, .semibold, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                Text((c.lastMessage.fromMe ? "You: " : "") + c.lastMessage.text)
                    .font(.geist(14, unread ? .medium : .regular, relativeTo: .subheadline))
                    .foregroundStyle(unread ? Color.ink : Color.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(shortAgo(c.lastMessage.createdAt))
                    .font(.geistMono(12, .medium, relativeTo: .caption))
                    .foregroundStyle(Color.muted)
                if unread {
                    Circle().fill(Color.ink).frame(width: 8, height: 8)
                } else if c.muted {
                    Text("muted").font(.geistMono(11, .medium, relativeTo: .caption2)).tracking(0.66).foregroundStyle(Color.muted)
                }
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 8)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(unread ? "\(c.unreadCount) unread" : (c.muted ? "Muted" : ""))
    }
}

// MARK: - Chat

@MainActor
final class ChatModel: ObservableObject {
    @Published var conversationID: String?
    @Published var them: MessagePerson
    @Published var myState = "accepted"
    @Published var muted = false
    @Published var theirLastReadID: Int64 = 0
    @Published var messages: [ChatMessage] = []
    @Published var hasMore = false
    @Published var loading = true
    @Published var error: String?
    @Published var draft = ""
    @Published var pendingBooks: [Book] = []
    @Published var pendingMedia: [PendingMedia] = []
    @Published var sending = false
    @Published var sendError: String?
    @Published var showShared = false
    @Published var shared: SharedList?
    @Published var sharedKind: String?
    @Published var gone = false
    @Published var toast: String?
    /// Bumped on every send that lands; drives the light haptic.
    @Published var sentCount = 0
    // One client id per draft, so a retried send after a timeout is not doubled.
    private var clientID = UUID().uuidString

    init(conversationID: String?, username: String?, draft: String = "") {
        self.conversationID = conversationID
        self.them = MessagePerson(username: username ?? "")
        self.draft = draft
    }

    func start() async {
        if conversationID == nil, !them.username.isEmpty {
            do {
                let w = try await MessageService.conversationWith(username: them.username)
                them = w.them
                conversationID = w.conversationID.isEmpty ? nil : w.conversationID
            } catch {
                self.error = error.localizedDescription
                loading = false
                return
            }
        }
        guard let id = conversationID else { loading = false; return }
        do {
            let p = try await MessageService.messages(id)
            apply(p)
            messages = p.messages
            hasMore = p.hasMore
            error = nil
            await markRead()
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func apply(_ p: ConversationPage) {
        them = p.them
        myState = p.state
        muted = p.muted
        theirLastReadID = p.theirLastReadID
    }

    // A request stays unread until accepted, so the sender does not see "Seen".
    private func markRead() async {
        guard let id = conversationID, myState != "request" else { return }
        try? await MessageService.markRead(id)
    }

    /// The polling path: whatever arrived since the newest message we hold.
    func poll() async {
        guard let id = conversationID, !loading else { return }
        let after = messages.last?.id
        guard let p = try? await MessageService.messages(id, after: after) else { return }
        apply(p)
        if after == nil { messages = p.messages; hasMore = p.hasMore; return }
        let known = Set(messages.map(\.id))
        let fresh = p.messages.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        messages += fresh
        if fresh.contains(where: { !$0.fromMe }) { await markRead() }
    }

    func loadOlder() async {
        guard let id = conversationID, let first = messages.first?.id,
              let p = try? await MessageService.messages(id, before: first) else { return }
        messages = p.messages + messages
        hasMore = p.hasMore
    }

    var uploading: Bool { pendingMedia.contains { $0.upload == nil } }

    var canSend: Bool {
        (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingBooks.isEmpty || !pendingMedia.isEmpty)
            && !sending && !uploading
    }

    func send() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        let atts = pendingBooks.map { AttachmentRef(kind: AttachKind.book, refID: $0.id) }
            + pendingMedia.compactMap { m in m.upload.map { AttachmentRef(kind: $0.kind, refID: $0.refID) } }
        if await post(body: body, attachments: atts, clientID: clientID) {
            clientID = UUID().uuidString
            draft = ""
            pendingBooks = []
            pendingMedia = []
        }
    }

    /// A GIF or sticker goes out on its own, leaving the draft alone.
    func sendNow(_ ref: AttachmentRef) async {
        guard !sending else { return }
        _ = await post(body: "", attachments: [ref], clientID: UUID().uuidString)
    }

    private func post(body: String, attachments: [AttachmentRef], clientID: String) async -> Bool {
        sending = true
        sendError = nil
        defer { sending = false }
        do {
            let r = try await MessageService.send(
                conversationID: conversationID,
                to: conversationID == nil ? [them.username] : nil,
                body: body,
                attachments: attachments,
                clientID: clientID
            )
            guard let msg = r.sent.first else {
                sendError = r.failed.first?.error ?? "Couldn't send"
                return false
            }
            conversationID = msg.conversationID
            if !messages.contains(where: { $0.id == msg.id }) { messages.append(msg) }
            myState = "accepted" // replying to a request accepts it
            sentCount += 1
            return true
        } catch {
            sendError = error.localizedDescription
            return false
        }
    }

    /// Picked photos and videos start uploading straight away, so Send is
    /// quick; it waits until every upload has its ref.
    func addMedia(_ items: [PhotosPickerItem]) {
        let room = 10 - pendingBooks.count - pendingMedia.count
        for item in items.prefix(max(room, 0)) {
            let pending = PendingMedia(kind: MediaPrep.isVideo(item) ? AttachKind.video : AttachKind.photo)
            pendingMedia.append(pending)
            Task { await upload(pending.id, item) }
        }
    }

    private func upload(_ id: UUID, _ item: PhotosPickerItem) async {
        do {
            let prepared = try await MediaPrep.prepare(item)
            updateMedia(id) { $0.preview = prepared.preview }
            let up = try await MessageService.uploadMedia(prepared.data, kind: prepared.kind, mimeType: prepared.mimeType)
            updateMedia(id) { $0.upload = up }
        } catch {
            pendingMedia.removeAll { $0.id == id }
            sendError = error.localizedDescription
        }
    }

    private func updateMedia(_ id: UUID, _ change: (inout PendingMedia) -> Void) {
        if let i = pendingMedia.firstIndex(where: { $0.id == id }) { change(&pendingMedia[i]) }
    }

    func unsend(_ m: ChatMessage) async {
        do {
            try await MessageService.unsend(m.id)
            if let i = messages.firstIndex(where: { $0.id == m.id }) {
                messages[i].unsent = true
                messages[i].body = ""
                messages[i].attachments = []
            }
        } catch { toast = error.localizedDescription }
    }

    func accept() async {
        guard let id = conversationID else { return }
        do { try await MessageService.accept(id); myState = "accepted"; await markRead() }
        catch { toast = error.localizedDescription }
    }

    func toggleMute() async {
        guard let id = conversationID else { return }
        do { try await MessageService.setMuted(id, !muted); muted.toggle(); toast = muted ? "Muted" : "Unmuted" }
        catch { toast = error.localizedDescription }
    }

    func clearChat() async {
        guard let id = conversationID else { return }
        do { try await MessageService.clear(id); gone = true }
        catch { toast = error.localizedDescription }
    }

    func block() async {
        do { try await ModerationService.block(username: them.username); gone = true }
        catch { toast = error.localizedDescription }
    }

    func report(contentType: String, contentID: String, reason: String) async {
        do {
            try await ModerationService.report(contentType: contentType, contentID: contentID, reason: reason)
            toast = "Reported. We review reports within 24 hours."
        } catch { toast = error.localizedDescription }
    }

    /// "Make a Fusion": drops your live Fusion link into this chat. It is the
    /// same one-time link as the profile's, so the first reader to fuse wins.
    func makeFusion() async {
        do {
            let inv: FusionInvite = try await APIClient.shared.request(
                path: Endpoints.fusionInvites, method: .post, requiresAuth: true
            )
            draft = "Fuse with me on PaperBoxd: \(inv.url)"
            await send()
        } catch {
            toast = error.localizedDescription
        }
    }

    func loadShared(_ kind: String?) async {
        guard let id = conversationID else { return }
        sharedKind = kind
        if let l = try? await MessageService.shared(id, kind: kind) { shared = l }
    }
}

struct ChatView: View {
    /// Opened straight into (a profile's Message), so it draws its own back.
    let isRoot: Bool
    let onBack: () -> Void
    let onOpen: (MessageAttachment) -> Void
    let onOpenFusionLink: (String) -> Void
    @StateObject private var model: ChatModel
    @State private var confirmBlock = false
    @State private var confirmClear = false
    @State private var confirmFusion = false
    @State private var unsendTarget: ChatMessage?
    @State private var reportTarget: ReportTarget?
    @State private var pickBook = false
    @State private var pickMedia = false
    @State private var mediaItems: [PhotosPickerItem] = []
    @State private var gifType: String?
    @State private var viewing: MessageAttachment?

    private struct ReportTarget: Identifiable {
        let contentType: String
        let contentID: String
        let title: String
        var id: String { contentType + contentID }
    }

    init(conversationID: String?, username: String?, draft: String = "", isRoot: Bool = false, onBack: @escaping () -> Void,
         onOpen: @escaping (MessageAttachment) -> Void, onOpenFusionLink: @escaping (String) -> Void = { _ in }) {
        self.isRoot = isRoot
        self.onBack = onBack
        self.onOpen = onOpen
        self.onOpenFusionLink = onOpenFusionLink
        _model = StateObject(wrappedValue: ChatModel(conversationID: conversationID, username: username, draft: draft))
    }

    private var firstName: String {
        let n = model.them.displayName.components(separatedBy: " ").first ?? ""
        return n.isEmpty ? "them" : n
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.conversationID != nil {
                Picker("View", selection: $model.showShared) {
                    Text("Chat").tag(false)
                    Text("Shared").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 8)
            }
            if model.showShared {
                SharedPane(model: model, onOpen: onOpen, onView: { viewing = $0 })
            } else {
                thread
                // AppInbox 02: a request is read-only until accepted.
                if model.myState == "request" { requestBox } else { composer }
            }
        }
        .background(Color.paper)
        .navigationTitle(model.them.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isRoot)
        .toolbar { toolbar }
        .toolbar(.hidden, for: .tabBar)
        .hidesBottomDock()
        .onChange(of: model.showShared) { _, on in if on { Task { await model.loadShared(model.sharedKind) } } }
        .sensoryFeedback(.impact(weight: .light), trigger: model.sentCount)
        .sensoryFeedback(.warning, trigger: confirmBlock) { _, on in on }
        .sensoryFeedback(.warning, trigger: confirmClear) { _, on in on }
        .sensoryFeedback(.warning, trigger: unsendTarget != nil) { _, on in on }
        .task {
            await model.start()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                await model.poll()
            }
        }
        .onChange(of: model.gone) { _, gone in if gone { onBack() } }
        .alert("Make a Fusion with \(firstName)?", isPresented: $confirmFusion) {
            Button("Send link") { Task { await model.makeFusion() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Sends your Fusion link here. When they tap Fuse, your two shelves line up side by side. The link works once.") }
        .alert("Block @\(model.them.username)?", isPresented: $confirmBlock) {
            Button("Block", role: .destructive) { Task { await model.block() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("They won't be able to message you, and this chat disappears for both of you.") }
        .alert("Delete this chat?", isPresented: $confirmClear) {
            Button("Delete", role: .destructive) { Task { await model.clearChat() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It's removed for you only. If they message again, the chat comes back from that message.") }
        .alert("Unsend message?", isPresented: Binding(get: { unsendTarget != nil }, set: { if !$0 { unsendTarget = nil } })) {
            Button("Unsend", role: .destructive) { if let m = unsendTarget { Task { await model.unsend(m) } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It's removed for both of you.") }
        .confirmationDialog(reportTarget?.title ?? "Report", isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }), titleVisibility: .visible) {
            ForEach(ModerationService.reportReasons, id: \.self) { reason in
                Button(reason) {
                    if let t = reportTarget { Task { await model.report(contentType: t.contentType, contentID: t.contentID, reason: reason) } }
                }
            }
        }
        .alert(model.toast ?? "", isPresented: Binding(get: { model.toast != nil }, set: { if !$0 { model.toast = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .photosPicker(isPresented: $pickMedia, selection: $mediaItems, maxSelectionCount: 10,
                      matching: .any(of: [.images, .videos]))
        .onChange(of: mediaItems) { _, items in
            guard !items.isEmpty else { return }
            model.addMedia(items)
            mediaItems = []
        }
        .sheet(item: Binding(get: { gifType.map { GifTab(type: $0) } }, set: { gifType = $0?.type })) { tab in
            GifPickerSheet(type: tab.type) { ref in
                gifType = nil
                Task { await model.sendNow(ref) }
            }
        }
        .fullScreenCover(item: $viewing) { MediaViewer(att: $0) }
        .sheet(isPresented: $pickBook) {
            BookPickerSheet { book in
                if model.pendingBooks.count < 10, !model.pendingBooks.contains(where: { $0.id == book.id }) {
                    model.pendingBooks.append(book)
                }
                pickBook = false
            }
        }
    }

    // MARK: Header

    /// Native bar: back, the reader (taps to their profile) and the options menu.
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if isRoot {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onBack) { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Back")
            }
        }
        ToolbarItem(placement: .principal) {
            Button {
                if !model.them.username.isEmpty {
                    onOpen(MessageAttachment(kind: AttachKind.profile, refID: model.them.userID,
                                             snapshot: .object(["username": .string(model.them.username)])))
                }
            } label: {
                HStack(spacing: 10) {
                    AvatarView(url: model.them.avatarURL, size: 32, name: model.them.displayName)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.them.displayName)
                            .font(.geist(16, .semibold, relativeTo: .headline))
                            .foregroundStyle(Color.ink)
                            .lineLimit(1)
                        if !model.them.username.isEmpty {
                            Text("@\(model.them.username)" + (model.muted ? " · muted" : ""))
                                .font(.geist(12, relativeTo: .caption))
                                .foregroundStyle(Color.muted)
                                .lineLimit(1)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens their profile")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Make a Fusion", systemImage: "circle.lefthalf.filled") { confirmFusion = true }
                if model.conversationID != nil {
                    Button(model.muted ? "Unmute" : "Mute", systemImage: model.muted ? "bell" : "bell.slash") {
                        Task { await model.toggleMute() }
                    }
                    Button("Delete chat", systemImage: "trash") { confirmClear = true }
                }
                Button("Report", systemImage: "flag") {
                    reportTarget = ReportTarget(contentType: "user", contentID: model.them.username, title: "Report @\(model.them.username)")
                }
                Button("Block", systemImage: "hand.raised", role: .destructive) { confirmBlock = true }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("Chat options")
        }
    }

    /// AppInbox 02: in place of the composer until the request is answered.
    private var requestBox: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("@\(model.them.username) wants to message you. They won't see that you've read this until you accept.")
                .font(.geist(14, relativeTo: .subheadline))
                .lineSpacing(3)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Accept") { Task { await model.accept() } }
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm, fullWidth: true))
                Button("Block") { confirmBlock = true }
                    .buttonStyle(CWButtonStyle(kind: .line, size: .sm, fullWidth: true))
                Button { confirmClear = true } label: { Text("Delete").foregroundStyle(Color.danger) }
                    .buttonStyle(CWButtonStyle(kind: .line, size: .sm, fullWidth: true))
            }
        }
        .padding(16)
        .background(Color.surface2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 12)
    }

    // MARK: Thread

    @ViewBuilder
    private var thread: some View {
        if model.loading {
            PBSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let e = model.error, model.messages.isEmpty {
            CalmState(.error(message: e, retry: { Task { await model.start() } }))
                .padding(CW.gutter)
                .frame(maxHeight: .infinity)
        } else if model.messages.isEmpty {
            emptyChat
        } else {
            let msgs = model.messages
            let newestMine = msgs.last.flatMap { $0.fromMe ? $0 : nil }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if model.hasMore {
                            Button("Load earlier") { Task { await model.loadOlder() } }
                                .font(.geist(13, .medium, relativeTo: .footnote)).foregroundStyle(Color.muted)
                                .frame(minHeight: 44)
                        }
                        ForEach(Array(msgs.enumerated()), id: \.element.id) { i, m in
                            let older = i > 0 ? msgs[i - 1] : nil
                            let newer = i + 1 < msgs.count ? msgs[i + 1] : nil
                            let newDay = older.map { !sameDay($0.createdAt, m.createdAt) } ?? true
                            let joinsOlder = !newDay && older?.fromMe == m.fromMe && minutesApart(older!.createdAt, m.createdAt) < 5
                            let joinsNewer = newer.map { $0.fromMe == m.fromMe && sameDay(m.createdAt, $0.createdAt) && minutesApart(m.createdAt, $0.createdAt) < 5 } ?? false
                            VStack(spacing: 0) {
                                if newDay {
                                    dayDivider(i == 0 && model.myState == "request" ? "Message request" : dayLabel(m.createdAt))
                                }
                                MessageBubble(
                                    m: m,
                                    joinsOlder: joinsOlder,
                                    joinsNewer: joinsNewer,
                                    seen: m.id == newestMine?.id && model.theirLastReadID >= m.id,
                                    onOpen: onOpen,
                                    onView: { viewing = $0 },
                                    onOpenFusionLink: onOpenFusionLink,
                                    onUnsend: { unsendTarget = m },
                                    onReport: {
                                        reportTarget = ReportTarget(contentType: "message", contentID: String(m.id), title: "Report message")
                                    }
                                )
                            }
                            .id(m.id)
                        }
                    }
                    .padding(.horizontal, CW.gutter)
                    .padding(.vertical, 8)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.last?.id) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
        }
    }

    /// Mono day label, centred, no rules.
    private func dayDivider(_ label: String) -> some View {
        Text(label)
            .cw(.label)
            .foregroundStyle(Color.muted)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }

    private var emptyChat: some View {
        VStack(spacing: 4) {
            AvatarView(url: model.them.avatarURL, size: 84, name: model.them.displayName)
            Text(model.them.displayName).cw(.title2).foregroundStyle(Color.ink)
                .padding(.top, 10)
            if !model.them.username.isEmpty {
                Text("@\(model.them.username)").cw(.footnote).foregroundStyle(Color.muted)
            }
            Text("Say hi, or send them a book.").cw(.callout).foregroundStyle(Color.muted)
                .padding(.top, 14)
        }
        .multilineTextAlignment(.center)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Composer

    /// Attach · a 44 pt capsule · send (ink only once there's something to send).
    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.pendingBooks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.pendingBooks) { b in
                            HStack(spacing: 8) {
                                BookCoverView(url: b.coverURL, width: 22, cornerRadius: 2)
                                Text(b.title).font(.geist(13, .medium, relativeTo: .footnote)).foregroundStyle(Color.ink)
                                    .lineLimit(1).frame(maxWidth: 120)
                                Button { model.pendingBooks.removeAll { $0.id == b.id } } label: {
                                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.muted)
                                        .frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(b.title)")
                            }
                            .padding(.leading, 6).padding(.vertical, 5)
                            .background(Color.surface2, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
            if !model.pendingMedia.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.pendingMedia) { m in pendingThumb(m) }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
                }
            }
            if let e = model.sendError {
                Text(e).cw(.footnote).foregroundStyle(Color.danger).padding(.leading, 8)
            }
            let canSend = model.canSend
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button("Book", systemImage: "book") { pickBook = true }
                    Button("Photo or video", systemImage: "photo.on.rectangle") { pickMedia = true }
                    Button("GIF", systemImage: "square.stack") { gifType = "gifs" }
                    Button("Sticker", systemImage: "face.smiling") { gifType = "stickers" }
                } label: {
                    Image(systemName: "plus").font(.system(size: 20)).foregroundStyle(Color.ink)
                        .frame(width: 40, height: 44)
                }
                .accessibilityLabel("Attach")
                TextField("Message…", text: $model.draft, prompt: fieldPrompt("Message…"), axis: .vertical)
                    .lineLimit(1...5)
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .tint(Color.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.line2, lineWidth: 1))
                Button { Task { await model.send() } } label: {
                    Group {
                        if model.sending { PBSpinner(tint: .onInk) }
                        else {
                            Image(DockTab.inbox.icon).resizable().frame(width: 20, height: 20)
                                .foregroundStyle(canSend ? Color.onInk : Color.muted)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .background(canSend ? Color.ink : Color.surface2, in: Circle())
                    .padding(.vertical, 2)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel("Send")
                .animation(.cwOut(CW.d1), value: canSend)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.paper)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    /// A picked photo/video in the composer: spinner until its upload lands.
    private func pendingThumb(_ m: PendingMedia) -> some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                if let img = m.preview {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Color.surface2
                }
                if m.upload == nil {
                    Color.black.opacity(0.25)
                    ProgressView().tint(.white)
                } else if m.kind == AttachKind.video {
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
            Button { model.pendingMedia.removeAll { $0.id == m.id } } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.onInk)
                    .frame(width: 20, height: 20).background(Color.ink, in: Circle())
            }
            .buttonStyle(.plain)
            .offset(x: 5, y: -5)
            .accessibilityLabel("Remove")
        }
    }
}

private struct GifTab: Identifiable {
    let type: String
    var id: String { type }
}

private struct MessageBubble: View {
    let m: ChatMessage
    let joinsOlder: Bool
    let joinsNewer: Bool
    let seen: Bool
    let onOpen: (MessageAttachment) -> Void
    let onView: (MessageAttachment) -> Void
    let onOpenFusionLink: (String) -> Void
    let onUnsend: () -> Void
    let onReport: () -> Void

    var body: some View {
        VStack(alignment: m.fromMe ? .trailing : .leading, spacing: 4) {
            if m.unsent {
                Text("Message unsent")
                    .font(.geist(13, relativeTo: .footnote)).foregroundStyle(Color.muted)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .overlay(Capsule().strokeBorder(Color.line2, lineWidth: 1))
            } else {
                ForEach(Array(m.attachments.enumerated()), id: \.offset) { _, a in
                    if a.isMedia {
                        MediaAttachmentView(att: a) { onView(a) }
                            .contextMenu { menu }
                    } else {
                        Button { onOpen(a) } label: { AttachmentCardView(att: a) }
                            .buttonStyle(.plain)
                            .contextMenu { menu }
                    }
                }
                if let token = fusionToken(m.body) {
                    Button { onOpenFusionLink(token) } label: { fusionInvite }
                        .buttonStyle(.plain)
                        .contextMenu { menu }
                } else if !m.body.isEmpty {
                    // Yours ink with paper text, theirs surface-2 with ink.
                    Text(m.body)
                        .font(.geist(15, relativeTo: .body))
                        .lineSpacing(3)
                        .foregroundStyle(m.fromMe ? Color.onInk : Color.ink)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(m.fromMe ? Color.ink : Color.surface2, in: shape)
                        .contentShape(.contextMenuPreview, shape)
                        // ponytail: fixed cap ≈ 78% of a phone's width; iPad bubbles stay phone-sized.
                        .frame(maxWidth: 280, alignment: m.fromMe ? .trailing : .leading)
                        .contextMenu { menu }
                }
            }
            if !joinsNewer || seen {
                Text([timeLabel(m.createdAt), seen ? "Seen" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.geist(11, relativeTo: .caption2)).foregroundStyle(Color.muted)
                    .padding(.horizontal, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: m.fromMe ? .trailing : .leading)
        .padding(.top, joinsOlder ? 2 : 8)
    }

    /// Tails: the corner on the sender's side tightens where bubbles join.
    private var shape: UnevenRoundedRectangle {
        let big: CGFloat = 20, small: CGFloat = 6
        return m.fromMe
            ? UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: big,
                                     bottomTrailingRadius: joinsNewer ? small : big, topTrailingRadius: joinsOlder ? small : big)
            : UnevenRoundedRectangle(topLeadingRadius: joinsOlder ? small : big, bottomLeadingRadius: joinsNewer ? small : big,
                                     bottomTrailingRadius: big, topTrailingRadius: big)
    }

    /// A Fusion link dropped into a chat, drawn as an invitation rather than a URL.
    private var fusionInvite: some View {
        VStack(alignment: .leading, spacing: 6) {
            MsgEyebrow(text: "Fusion invite")
            Text("Two tastes. One discovery.").font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink)
            Text(m.fromMe ? "Waiting for them to fuse. The link works once." : "Tap to line up your shelves side by side.")
                .cw(.footnote).foregroundStyle(Color.muted)
            if !m.fromMe { OpenLine(text: "Fuse →").padding(.top, 4) }
        }
        .messageCard()
    }

    @ViewBuilder private var menu: some View {
        if m.fromMe {
            Button("Unsend", role: .destructive, action: onUnsend)
        } else {
            Button("Report", role: .destructive, action: onReport)
        }
    }
}

// MARK: - Shared tab

private struct KindTab: Hashable { let kind: String?; let label: String }

private let kindTabs: [KindTab] = [
    KindTab(kind: nil, label: "All"), KindTab(kind: AttachKind.book, label: "Books"),
    KindTab(kind: AttachKind.list, label: "Lists"), KindTab(kind: AttachKind.thought, label: "Thoughts"),
    KindTab(kind: AttachKind.profile, label: "Readers"), KindTab(kind: AttachKind.fusion, label: "Fusions"),
    KindTab(kind: AttachKind.photo, label: "Photos"), KindTab(kind: AttachKind.video, label: "Videos")
]

private struct SharedPane: View {
    @ObservedObject var model: ChatModel
    let onOpen: (MessageAttachment) -> Void
    let onView: (MessageAttachment) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(kindTabs, id: \.self) { tab in
                        let kind = tab.kind, label = tab.label
                        let n = kind == nil ? model.shared?.counts.values.reduce(0, +) : kind.flatMap { model.shared?.counts[$0] }
                        if kind == nil || (n ?? 0) > 0 {
                            CWChip(title: (n ?? 0) > 0 ? "\(label) \(n!)" : label, isOn: model.sharedKind == kind) {
                                Task { await model.loadShared(kind) }
                            }
                        }
                    }
                }
                .padding(.horizontal, CW.gutter)
            }
            .sensoryFeedback(.selection, trigger: model.sharedKind)
            if let shared = model.shared {
                if shared.items.isEmpty {
                    Text("Everything you two send each other collects here.")
                        .cw(.callout).foregroundStyle(Color.muted)
                        .multilineTextAlignment(.center)
                        .padding(40)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(shared.items) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    MsgEyebrow(text: (item.fromMe ? "YOU" : "@\(model.them.username)".uppercased()) + " · " + shortAgo(item.createdAt).uppercased())
                                    if item.attachment.isMedia {
                                        MediaAttachmentView(att: item.attachment) { onView(item.attachment) }
                                    } else {
                                        Button { onOpen(item.attachment) } label: { AttachmentCardView(att: item.attachment) }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(CW.gutter)
                    }
                }
            } else {
                PBSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Attachment card

/// A Paperboxd object inside a message, drawn from its send-time snapshot so it
/// still renders after the object changes. Tapping opens the live object.
struct AttachmentCardView: View {
    let att: MessageAttachment

    var body: some View {
        if att.kind == AttachKind.book { bookCard } else { objectCard }
    }

    /// A book gets the full treatment: cover, meta line, and a short blurb so
    /// the recipient knows what it is before tapping. Older cards have no blurb.
    private var bookCard: some View {
        let blurb = att.str("description")
        let meta = [
            "Book",
            att.int("year").map(String.init),
            att.int("page_count").flatMap { $0 > 0 ? "\($0) pp" : nil },
        ].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                BookCoverView(url: att.str("cover_url"), width: 56, cornerRadius: 3, title: att.str("title"))
                VStack(alignment: .leading, spacing: 3) {
                    MsgEyebrow(text: meta)
                    Text(att.str("title"))
                        .font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    let authors = att.strings("authors").joined(separator: ", ")
                    if !authors.isEmpty {
                        Text("by \(authors)").cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                    }
                    if let rating = att.double("rating"), rating > 0 {
                        Text("★ \(String(format: "%.1f", rating))")
                            .font(.geistMono(11, .semibold, relativeTo: .caption2)).foregroundStyle(Color.ink)
                            .padding(.top, 2)
                    }
                }
            }
            if !blurb.isEmpty {
                Text(blurb)
                    .cw(.footnote)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            OpenLine(text: "Open book →")
        }
        .messageCard()
    }

    private var objectCard: some View {
        let known = [AttachKind.list, AttachKind.thought, AttachKind.profile, AttachKind.fusion].contains(att.kind)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                switch att.kind {
                case AttachKind.list:
                    ZStack(alignment: .leading) {
                        ForEach(Array(att.strings("covers").prefix(3).enumerated()), id: \.offset) { i, url in
                            BookCoverView(url: url, width: 36, cornerRadius: 3).offset(x: CGFloat(i) * 10)
                        }
                    }
                    .frame(width: 58, alignment: .leading)
                    let n = att.int("book_count") ?? 0
                    cardText("List · \(n) \(n == 1 ? "book" : "books")", att.str("title"), "by @\(att.str("owner_username"))")
                case AttachKind.thought:
                    if !att.str("book_cover_url").isEmpty {
                        BookCoverView(url: att.str("book_cover_url"), width: 40, cornerRadius: 3, title: att.str("book_title"))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        MsgEyebrow(text: "Thought · @\(att.str("author_username"))")
                        Text("“\(att.str("excerpt"))”").font(.geist(14, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(4)
                        if !att.str("book_title").isEmpty {
                            Text(att.str("book_title")).cw(.caption).foregroundStyle(Color.muted).lineLimit(1)
                        }
                    }
                case AttachKind.profile:
                    AvatarView(url: att.str("avatar_url").isEmpty ? nil : att.str("avatar_url"), size: 44,
                               name: att.str("name").isEmpty ? att.str("username") : att.str("name"))
                    cardText("Reader", att.str("name").isEmpty ? att.str("username") : att.str("name"), "@\(att.str("username"))")
                case AttachKind.fusion:
                    let readers = att.readers
                    ZStack(alignment: .leading) {
                        ForEach(Array(readers.prefix(2).enumerated()), id: \.offset) { i, r in
                            AvatarView(url: r.avatarURL, size: 36, ringColor: .surface, ringWidth: 2, name: r.displayName)
                                .offset(x: CGFloat(i) * 22)
                        }
                    }
                    .frame(width: 60, alignment: .leading)
                    let score = att.int("score")
                    cardText("Fusion",
                             readers.map { $0.displayName.components(separatedBy: " ").first ?? $0.displayName }.joined(separator: " + "),
                             score.map { "\($0)% taste match" } ?? "Taste Fusion")
                default:
                    cardText("Paperboxd", "Unsupported card", "Update the app to see this")
                }
                Spacer(minLength: 0)
            }
            if known { OpenLine(text: "Open →") }
        }
        .messageCard()
    }

    private func cardText(_ eyebrow: String, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            MsgEyebrow(text: eyebrow)
            Text(title).font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(2)
            if !sub.isEmpty { Text(sub).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1) }
        }
    }
}

private extension View {
    /// AppInbox card: surface, hairline, radius 20, 250 wide.
    func messageCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return padding(12)
            .frame(width: 250, alignment: .leading)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
            .contentShape(.contextMenuPreview, shape)
    }
}

/// "Open book →": mono 12/600 at +0.08em.
private struct OpenLine: View {
    let text: String
    var body: some View {
        Text(text).font(.geistMono(12, .semibold, relativeTo: .caption)).tracking(0.96).foregroundStyle(Color.ink)
    }
}

// MARK: - Send on Paperboxd

@MainActor
final class SendModel: ObservableObject {
    @Published var query = ""
    @Published var recents: [MessagePerson] = []
    @Published var results: [MessagePerson] = []
    @Published var selected: [MessagePerson] = []
    @Published var note = ""
    @Published var sending = false
    @Published var error: String?
    private var searchTask: Task<Void, Never>?

    func loadRecents() async {
        if let l = try? await MessageService.conversations(box: "accepted") {
            recents = Array(l.conversations.prefix(12).map(\.them))
        }
    }

    func search(_ q: String) {
        searchTask?.cancel()
        let trimmed = q.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { results = []; return }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            var comps = URLComponents(string: Endpoints.searchUsers)!
            comps.queryItems = [URLQueryItem(name: "query", value: trimmed), URLQueryItem(name: "page_size", value: "15")]
            if let r: UserListResponse = try? await APIClient.shared.request(path: comps.string ?? Endpoints.searchUsers, requiresAuth: true) {
                results = r.users.map { MessagePerson(userID: $0.id, username: $0.username, name: $0.name, avatarURL: $0.avatarURL) }
            }
        }
    }

    func toggle(_ p: MessagePerson) {
        if selected.contains(where: { $0.username == p.username }) {
            selected.removeAll { $0.username == p.username }
        } else if selected.count >= 5 {
            error = "You can send to 5 readers at a time"
        } else {
            selected.append(p)
            error = nil
        }
    }

    func send(_ attachment: AttachmentRef) async -> Bool {
        guard !selected.isEmpty, !sending else { return false }
        sending = true
        defer { sending = false }
        do {
            let r = try await MessageService.send(
                conversationID: nil, to: selected.map(\.username),
                body: note.trimmingCharacters(in: .whitespacesAndNewlines), attachments: [attachment]
            )
            if r.sent.isEmpty { error = r.failed.first?.error ?? "Couldn't send"; return false }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

/// "Send on Paperboxd" (AppInbox 05): pick up to five readers from a grid of
/// recent chats or a search, add an optional line, and the object lands in
/// each DM as a card.
struct SendSheetView: View {
    let attachment: AttachmentRef
    var onSent: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = SendModel()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Send on Paperboxd").cw(.title3).foregroundStyle(Color.ink)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)) }
                    .buttonStyle(CWButtonStyle(kind: .soft, size: .sm, icon: true))
                    .accessibilityLabel("Close")
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
            .padding(.bottom, 10)

            CWSearchField(placeholder: "Search readers", text: $model.query)
                .onChange(of: model.query) { _, q in model.search(q) }
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 12)

            let people = model.query.isEmpty ? model.recents : model.results
            if model.query.isEmpty && !people.isEmpty {
                Text("Recent").cw(.label).foregroundStyle(Color.muted)
                    .padding(.horizontal, CW.gutter)
                    .padding(.bottom, 10)
            }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(people, id: \.username) { p in pick(p) }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.vertical, 4)
                if people.isEmpty {
                    Text(model.query.isEmpty ? "Search for a reader to send this to." : "No readers found.")
                        .cw(.footnote).foregroundStyle(Color.muted)
                        .padding(.vertical, 16)
                        .padding(.horizontal, CW.gutter)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .scrollDismissesKeyboard(.interactively)

            if !model.selected.isEmpty {
                TextField("Add a message (optional)", text: $model.note, prompt: fieldPrompt("Add a message (optional)"), axis: .vertical)
                    .lineLimit(1...4)
                    .font(.geist(16, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .tint(Color.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(minHeight: 52)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous).strokeBorder(Color.line2, lineWidth: 1))
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 14)
            }
            if let e = model.error {
                Text(e).cw(.footnote).foregroundStyle(Color.danger)
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 8)
            }

            let n = model.selected.count
            Button {
                Task { if await model.send(attachment) { onSent(); dismiss() } }
            } label: {
                Text(n == 0 ? "Choose readers" : n == 1 ? "Send" : "Send separately to \(n)")
            }
            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true, loading: model.sending))
            .disabled(n == 0 || model.sending)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 12)
            Text("You can send to 5 readers at a time")
                .cw(.footnote).foregroundStyle(Color.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .background(Color.surface)
        .presentationDetents([.large])
        .presentationBackground(Color.surface)
        .sensoryFeedback(.selection, trigger: model.selected.count)
        .task { await model.loadRecents() }
    }

    /// A 64 pt face, first name below, an ink tick when picked.
    private func pick(_ p: MessagePerson) -> some View {
        let on = model.selected.contains { $0.username == p.username }
        return Button { model.toggle(p) } label: {
            VStack(spacing: 6) {
                AvatarView(url: p.avatarURL, size: 64, name: p.displayName)
                    .overlay(alignment: .bottomTrailing) {
                        if on {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.onInk)
                                .frame(width: 22, height: 22)
                                .background(Color.ink, in: Circle())
                                .overlay(Circle().stroke(Color.surface, lineWidth: 2))
                                .offset(x: 4, y: 2)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                Text(p.displayName.components(separatedBy: " ").first ?? p.username)
                    .font(.geist(12, relativeTo: .caption))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .animation(.cwSpring, value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(p.displayName)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The sheets' search capsule: surface-2, search glyph, 44 tall.
struct CWSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(DockTab.search.icon).resizable().frame(width: 18, height: 18).foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text, prompt: fieldPrompt(placeholder))
                .font(.geist(16, relativeTo: .body))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(Color.surface2, in: Capsule())
    }
}

// MARK: - Book picker

private struct BookPickerSheet: View {
    let onPick: (Book) -> Void
    @State private var query = ""
    @State private var results: [Book] = []
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send a book").cw(.title3).foregroundStyle(Color.ink)
            CWSearchField(placeholder: "Search books", text: $query)
                .onChange(of: query) { _, q in search(q) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(results) { b in
                        Button { onPick(b) } label: {
                            HStack(spacing: 12) {
                                BookCoverView(url: b.coverURL, width: 40, cornerRadius: 3, title: b.title)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.title).font(.geist(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.ink).lineLimit(2)
                                    Text(b.authorLine).cw(.caption).fontWeight(.regular).foregroundStyle(Color.muted).lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(CW.gutter)
        .background(Color.surface)
        .presentationBackground(Color.surface)
    }

    private func search(_ q: String) {
        searchTask?.cancel()
        let trimmed = q.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { results = []; return }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            let resp: BookListResponse? = try? await APIClient.shared.request(path: Endpoints.searchBooks + "?q=\(encoded)&page_size=15")
            results = resp?.items ?? []
        }
    }
}

// MARK: - Small shared pieces

/// A card's mono label ("Book · 2021 · 476 pp").
private struct MsgEyebrow: View {
    let text: String
    var body: some View {
        Text(text).cw(.label).foregroundStyle(Color.muted).lineLimit(1)
    }
}

/// Chat day divider: "Today", "Yesterday", "Monday", "12 Sep", "12 Sep 2025".
func dayLabel(_ iso: String) -> String {
    guard let d = ISO8601.parse(iso) else { return "" }
    let cal = Calendar.current
    if cal.isDateInToday(d) { return "Today" }
    if cal.isDateInYesterday(d) { return "Yesterday" }
    let f = DateFormatter()
    if let days = cal.dateComponents([.day], from: d, to: Date()).day, days < 7 { f.dateFormat = "EEEE" }
    else if cal.component(.year, from: d) == cal.component(.year, from: Date()) { f.dateFormat = "d MMM" }
    else { f.dateFormat = "d MMM yyyy" }
    return f.string(from: d)
}

/// "10:42" in the device's locale.
func timeLabel(_ iso: String) -> String {
    guard let d = ISO8601.parse(iso) else { return "" }
    return d.formatted(date: .omitted, time: .shortened)
}

func sameDay(_ a: String, _ b: String) -> Bool {
    guard let x = ISO8601.parse(a), let y = ISO8601.parse(b) else { return false }
    return Calendar.current.isDate(x, inSameDayAs: y)
}

func minutesApart(_ a: String, _ b: String) -> Double {
    guard let x = ISO8601.parse(a), let y = ISO8601.parse(b) else { return .infinity }
    return abs(y.timeIntervalSince(x)) / 60
}

/// The Fusion invite token in a message body, if it carries one.
func fusionToken(_ body: String) -> String? {
    guard let r = body.range(of: #"https://(www\.)?paperboxd\.in/fusion/[a-km-np-z2-9]{12}"#, options: .regularExpression) else { return nil }
    return String(body[r].suffix(12))
}

/// "now", "5m", "3h", "Yesterday", "Mon", "12 Sep".
func shortAgo(_ iso: String) -> String {
    guard let date = ISO8601.parse(iso) else { return "" }
    let secs = Date().timeIntervalSince(date)
    let cal = Calendar.current
    if secs < 60 { return "now" }
    if secs < 3600 { return "\(Int(secs / 60))m" }
    if cal.isDateInToday(date) { return "\(Int(secs / 3600))h" }
    if cal.isDateInYesterday(date) { return "Yesterday" }
    let f = DateFormatter()
    f.dateFormat = secs < 7 * 86_400 ? "EEE" : "d MMM"
    return f.string(from: date)
}
