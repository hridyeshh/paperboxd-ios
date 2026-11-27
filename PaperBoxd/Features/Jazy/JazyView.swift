import SwiftUI

/// Ask Jazy — vibe search plus the Scan & Know entry, drawn as a shelf
/// (boards AppJazyEntry, AppJazyAsk, AppJazyPull). Four beats:
///
///   01 label   write a feeling on the shelf label
///   02 pull    the shelf runs past a fixed reading rule; the log says what is happening
///   03 hinge   one cover comes out of the wall            (JazyResultsDeck)
///   04 match   the screen exhales to surface              (JazyResultsDeck)
///
/// Paper and ink; covers and spines carry the only colour.
enum JZ {
    /// The index chips tucked behind the label. Four fit at 393 pt.
    static let tabs = ["cosy", "wreck me", "found family", "gothic"]
}

struct JazyView: View {
    let user: User

    init(user: User, initialQuery: String = "") {
        self.user = user
        _query = State(initialValue: initialQuery)
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("pb_scans_remaining") private var scansRemaining: Int = 3
    @AppStorage("pb_scans_unlimited") private var scansUnlimited = false

    @State private var query = ""
    /// The chip tapped last turns ink.
    @State private var lastTab: String?
    @FocusState private var focused: Bool
    @State private var showScan = false
    @State private var matches: [VibeMatch] = []
    @State private var isSearching = false
    @State private var failure: Failure?
    @State private var failureCount = 0
    @State private var showResults = false
    /// Conversation state. The session lets "shorter" refine the last ask; the
    /// pending question is what Jazy wants settled before answering it.
    @State private var sessionId: String?
    @State private var pendingQuestion: (text: String, options: [String])?
    @State private var deckIntro: String?
    /// What the deck header quotes: the raw ask, or on a refinement the
    /// accumulated one — "shorter" alone would read as a search for that word.
    @State private var deckAsk = ""
    /// The line under the quote while the shelf runs: what Jazy heard.
    @State private var pullContext: (label: String, value: String)?
    /// Bookshelf + TBR size, loaded once per open. Nil = unknown, and unknown
    /// always lets the scan through.
    @State private var shelfSize: Int?
    @State private var showTasteGate = false
    /// Ask Jazy is Plus-only. `isActive == false` opens the paywall before
    /// the ask; unknown (nil) lets it through and the backend's 402 opens it.
    @ObservedObject private var plus = PlusStore.shared
    @State private var showPaywall = false

    private var hasText: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Not thinking-theatre: the shelf has to be on screen long enough to read
    /// as a shelf. Under this it flashes and looks like a glitch.
    private static let minPullDisplay: TimeInterval = 0.8

    /// The one calm line under the buttons when a pull brings back no deck.
    private enum Failure: Equatable {
        case empty, offline, jammed(String)

        var text: String {
            switch self {
            case .empty: "Nothing on this shelf — try dropping a word"
            case .offline: "Jazy needs a connection to pull a shelf. Your label is kept."
            case let .jammed(message): message
            }
        }

        var icon: String {
            switch self {
            case .empty: "books.vertical"
            case .offline: "wifi.slash"
            case .jammed: "exclamationmark.circle"
            }
        }
    }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()

            if showResults {
                JazyResultsDeck(query: deckAsk.isEmpty ? query : deckAsk, intro: deckIntro, matches: matches, user: user) {
                    withAnimation(.easeInOut(duration: 0.4)) { showResults = false }
                }
                .transition(.opacity)
            } else if isSearching {
                JazyPullingView(query: query, context: pullContext)
                    .transition(.opacity)
            } else {
                entryLayer
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: $showTasteGate) {
            JazyTasteGateSheet(shelfSize: shelfSize ?? 0) { showTasteGate = false }
        }
        .sheet(isPresented: $showPaywall) {
            PlusPaywallView(feature: .jazy,
                            onUnlocked: { showPaywall = false; submit() },
                            onDismiss: { showPaywall = false })
        }
        .fullScreenCover(isPresented: $showScan) { ScanFlowView() }
        .sensoryFeedback(.warning, trigger: failureCount)
        // Loaded up front so tapping the camera never waits on the network.
        .task { shelfSize = await JazyTaste.shelfSize(username: user.username) }
    }

    /// Scan & Know scores a book against what you already read, so it needs a
    /// shelf to score against. Under `JazyTaste.minimumShelf` the camera asks
    /// for a few books first. Unknown shelf size (offline, request failed)
    /// always lets the scan through — a hiccup must not remove a feature.
    private func openScan() {
        if let shelfSize, shelfSize < JazyTaste.minimumShelf {
            showTasteGate = true
        } else {
            showScan = true
        }
    }

    // MARK: - 01 · Shelf label

    private var entryLayer: some View {
        ZStack(alignment: .top) {
            // The parked shelf and the footer stay where they are; the
            // keyboard covers them rather than pushing them up.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                JazyShelfWall(moving: false, reading: false)
                    .frame(height: 360)
                    .opacity(0.30)
                    .saturation(0.55)
                    .padding(.bottom, 14)
                HStack {
                    Text(scansUnlimited ? "Unlimited scans · Plus" : "\(scansRemaining) free scans left")
                    Spacer()
                    Text("01 / label")
                }
                .cw(.label)
                .foregroundStyle(Color.muted)
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 12)
            }
            .allowsHitTesting(false)
            .ignoresSafeArea(.keyboard)

            VStack(spacing: 0) {
                header
                if failure == .offline {
                    CalmState(.offline(message: "No internet connection"))
                        .padding(.horizontal, 12)
                        .transition(.opacity)
                } else {
                    Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, CW.gutter)
                }

                ScrollView {
                    VStack(spacing: 0) {
                        tabRow
                        shelfLabel
                        actions
                        if let failure {
                            failureNote(failure)
                                .transition(.opacity)
                        }
                        if let pendingQuestion {
                            question(pendingQuestion)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, CW.gutter)
                    .padding(.bottom, 40)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .animation(.easeInOut(duration: 0.28), value: focused)
        .animation(.easeInOut(duration: CW.d2), value: failure)
        .onChange(of: query) { if query.isEmpty { lastTab = nil } }
    }

    private var header: some View {
        HStack {
            Text("Ask Jazy").cw(.label).foregroundStyle(Color.ink)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44)
                    .cwGlassCircle()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Ask Jazy")
        }
        .frame(height: 58)
        .padding(.leading, CW.gutter)
        .padding(.trailing, 16)
    }

    /// Index chips clipped to the top edge of the label. The bottom 14 pt
    /// tuck under the card, so the target stays 44 while 30 show.
    private var tabRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(JZ.tabs, id: \.self) { tab in
                    let on = tab == lastTab
                    let shape = UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10, style: .continuous)
                    Button {
                        let trimmed = query.trimmingCharacters(in: .whitespaces)
                        query = trimmed.isEmpty ? tab : trimmed + " " + tab
                        lastTab = tab
                        focused = true
                    } label: {
                        Text(tab)
                            .cw(.label)
                            .foregroundStyle(on ? Color.onInk : Color.ink)
                            .padding(.horizontal, 11)
                            .padding(.top, 8)
                            .frame(height: 44, alignment: .top)
                            .background(on ? Color.ink : Color.surface2, in: shape)
                            .overlay { if !on { shape.strokeBorder(Color.line, lineWidth: 1) } }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.leading, 6)
        }
        .scrollClipDisabled()
        .padding(.top, focused ? 14 : 30)
        .padding(.bottom, -14)
    }

    private var shelfLabel: some View {
        let card = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Shelf label").cw(.label).foregroundStyle(Color.muted)
                Spacer()
                PipFace(thinking: hasText)
                    .pipSized(30)
                    .padding(.top, -6)
                    .padding(.trailing, -2)
                    .accessibilityHidden(true)
            }

            Text("What shelf are you looking for?")
                .font(.geist(25, .semibold, relativeTo: .title2))
                .tracking(-0.75)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            TextField("", text: $query, prompt: Text("a cosy autumn mystery…").foregroundStyle(Color.muted))
                .focused($focused)
                .font(.geist(17, relativeTo: .body))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { submit() }
                .accessibilityLabel("Shelf label")
                .frame(minHeight: 34)
                .padding(.bottom, 8)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(focused ? Color.ink : Color.line2).frame(height: 1.5)
                }
                .padding(.top, 16)

            Text("Write a feeling, not a title")
                .cw(.label)
                .foregroundStyle(Color.muted)
                .padding(.top, 10)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { card.fill(Color.surface).coverShadow() }
        .overlay(card.strokeBorder(Color.line, lineWidth: 1))
    }

    /// Vibe search and Scan are siblings: same height, same row.
    private var actions: some View {
        HStack(spacing: 10) {
            Button { submit() } label: {
                HStack(spacing: 8) {
                    Text("Pull the shelf")
                    Image(systemName: "arrow.right")
                }
                .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            .disabled(!hasText || isSearching)

            Button(action: openScan) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 20))
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(CWButtonStyle(kind: .line, icon: true))
            .accessibilityLabel("Scan a cover")
        }
        .padding(.top, 16)
    }

    private func failureNote(_ failure: Failure) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: failure.icon)
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text(failure.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.geist(14, relativeTo: .subheadline))
        .foregroundStyle(Color.ink)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Color.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 16)
    }

    /// Jazy's one question. Two taps, no form: an option re-sends the same
    /// ask with the answer attached, and Jazy never asks a second time.
    private func question(_ q: (text: String, options: [String])) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                PipFace()
                    .pipSized(20)
                    .frame(width: 32, height: 32)
                    .background(Color.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Color.line2, lineWidth: 1))
                    .padding(.top, -4)
                    .accessibilityHidden(true)
                Text(q.text)
                    .font(.geist(17, .medium, relativeTo: .body))
                    .tracking(-0.2)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                ForEach(q.options, id: \.self) { option in
                    Button(option) { submit(answer: option) }
                        .buttonStyle(CWButtonStyle(kind: .line, size: .md, fullWidth: true))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 20)
    }

    // MARK: - Ask

    private func submit(answer: String? = nil) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !isSearching else { return }
        focused = false
        if plus.isActive == false {
            showPaywall = true
            return
        }
        failure = nil
        pendingQuestion = nil
        // A follow-up keeps the session, so the pull names what it refines.
        pullContext = answer.map { ("You answered", $0) }
            ?? (sessionId != nil && !deckAsk.isEmpty ? ("Refining", deckAsk) : nil)
        withAnimation(.easeInOut(duration: 0.3)) { isSearching = true }
        let startedAt = Date()
        Task {
            do {
                let turn = try await JazyService.ask(q, sessionId: sessionId, answer: answer)
                await holdPullingPage(since: startedAt)
                await MainActor.run {
                    sessionId = turn.sessionId
                    // One question, then an answer. Jazy never asks twice in a
                    // row — the second ask always sends the reply along.
                    if turn.isQuestion, let question = turn.question, answer == nil {
                        withAnimation(.easeInOut(duration: 0.3)) { isSearching = false }
                        pendingQuestion = (question, turn.options ?? [])
                        return
                    }
                    guard !turn.items.isEmpty else {
                        fail(.empty)
                        return
                    }
                    matches = turn.items
                    deckIntro = turn.intro
                    deckAsk = (turn.refined ? turn.understood : nil) ?? q
                    withAnimation(.easeInOut(duration: 0.45)) {
                        isSearching = false
                        showResults = true
                    }
                }
            } catch {
                await holdPullingPage(since: startedAt)
                await MainActor.run {
                    switch error as? APIError {
                    case .subscriptionRequired:
                        withAnimation(.easeInOut(duration: 0.3)) { isSearching = false }
                        showPaywall = true
                    case .transport:
                        fail(.offline)
                    case .decoding, .invalidResponse, nil:
                        fail(.jammed("Shelf jammed — try again"))
                    case let apiError?:
                        fail(.jammed(apiError.errorDescription ?? "Shelf jammed — try again"))
                    }
                }
            }
        }
    }

    private func fail(_ f: Failure) {
        withAnimation(.easeInOut(duration: 0.3)) { isSearching = false }
        failure = f
        failureCount += 1
        AccessibilityNotification.Announcement(f.text).post()
    }

    private func holdPullingPage(since startedAt: Date) async {
        let remaining = Self.minPullDisplay - Date().timeIntervalSince(startedAt)
        guard remaining > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
    }
}

// MARK: - 02 · Pulling the shelf

/// The wait, as a machine at work rather than a thinking indicator: the shelf
/// runs past under a fixed reading rule, and the log says what is actually
/// happening. No close button; it is never long.
private struct JazyPullingView: View {
    let query: String
    let context: (label: String, value: String)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lines = 0
    @State private var flags = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Pulling the shelf").foregroundStyle(Color.ink)
                    Spacer()
                    Text("02 / pull").foregroundStyle(Color.muted)
                }
                .cw(.label)
                .padding(.top, 16)

                Rectangle().fill(Color.line).frame(height: 1).padding(.top, 14)

                HStack(spacing: 11) {
                    PaperBoxdMark()
                        .fill(Color.ink, style: FillStyle(eoFill: true))
                        .frame(width: 25, height: 18)
                        .accessibilityHidden(true)
                    Text("“\(query)”")
                        .font(.geist(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ink2)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                .padding(.top, 14)

                if let context {
                    HStack(spacing: 8) {
                        Text(context.label).cw(.label).foregroundStyle(Color.muted)
                        Text(context.value)
                            .font(.geist(12, .semibold, relativeTo: .caption))
                            .foregroundStyle(Color.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .frame(minHeight: 24)
                            .background(Color.surface2, in: Capsule())
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, CW.gutter)

            JazyShelfWall(moving: !reduceMotion, reading: true)
                .frame(height: 246)
                .padding(.top, 14)

            log
                .padding(.horizontal, CW.gutter)
                .padding(.top, 18)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(flags)")
                    .font(.geistMono(30, .medium, relativeTo: .title))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(Color.ink)
                Text("spines flagged").cw(.label).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 18)

            Spacer(minLength: 0)

            JazyMarquee(text: "Pulling —")
                .padding(.bottom, 8)
        }
        // The board's replay: log lines at 0.25 / 0.6 / 0.95 s (200 ms apart
        // under reduced motion), flags counting up every 0.23 s.
        .task {
            let gaps = reduceMotion ? [0.25, 0.2, 0.2] : [0.25, 0.35, 0.35]
            for (i, gap) in gaps.enumerated() {
                try? await Task.sleep(for: .seconds(gap))
                withAnimation(.cwOut(reduceMotion ? CW.d2 : CW.d3)) { lines = i + 1 }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(0.3))
            for k in 1...JazyShelfWall.flaggedCount {
                try? await Task.sleep(for: .seconds(0.23))
                withAnimation(.cwOut(CW.d2)) { flags = k }
            }
        }
    }

    private var log: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 0) {
            HStack {
                Text("Log")
                Spacer()
                Text("live")
            }
            .cw(.label)
            .foregroundStyle(Color.muted)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Rectangle().fill(Color.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 5) {
                if lines >= 1 { logLine("> embedding query", Color.muted) }
                if lines >= 2 { logLine("> reading the shelves", Color.ink2) }
                if lines >= 3 { logLine("> scoring pace · tone · length", Color.ink, caret: true) }
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .background(Color.surface, in: shape)
        .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
    }

    private func logLine(_ text: String, _ color: Color, caret: Bool = false) -> some View {
        HStack(spacing: 3) {
            Text(text)
                .font(.geistMono(12, relativeTo: .caption))
                .foregroundStyle(color)
            if caret { BlockCaret() }
        }
        .transition(.opacity)
    }
}

/// The log's block caret, blinking on a 1.06 s step; still under reduced motion.
struct BlockCaret: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.53)) { timeline in
            let on = reduceMotion || Int(timeline.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0
            Rectangle().fill(Color.ink).frame(width: 7, height: 13).opacity(on ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// "Pulling —" running along the bottom edge between hairlines, a 16 s loop.
private struct JazyMarquee: View {
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cellWidth: CGFloat = 1

    var body: some View {
        // The text rides in an overlay so its width never widens the screen.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .overlay(alignment: .leading) {
                TimelineView(.animation(paused: reduceMotion)) { timeline in
                    let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 16) / 16
                    HStack(spacing: 0) { cell; cell }
                        .offset(x: -CGFloat(phase) * cellWidth)
                }
            }
            .clipped()
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
        .accessibilityHidden(true)
    }

    private var cell: some View {
        Text(String(repeating: text.uppercased() + " ", count: 8))
            .font(.geistMono(12, .medium))
            .tracking(3.1)
            .foregroundStyle(Color.ink2)
            .lineLimit(1)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cellWidth = max(1, $0) }
    }
}

// MARK: - The shelf

/// Two ranks of spines running at different speeds. The speed gap is the
/// whole effect — it reads as a deep shelf being gone through, not a strip
/// sliding sideways. Nothing here loads: it is geometry, so the wait costs
/// nothing and cannot itself be slow.
struct JazyShelfWall: View {
    /// False on the label screen (parked) and under reduced motion.
    var moving: Bool = true
    /// The reading rule and the flagged spines; off when parked.
    var reading: Bool = true

    private struct Rank {
        let spines: [CoverMath.Spine]
        /// Points per second.
        let speed: Double
        let opacity: Double
        /// Distance from the bottom edge to where this rank stands.
        let base: CGFloat

        var cellWidth: Double { spines.reduce(0) { $0 + $1.width } }
    }

    /// Spine colours: the typeset cover palette.
    static let palette = CoverMath.fallbackHex.map { Color(rgb: $0) }

    // Same seeds as the board, so it is the same shelf every time it opens.
    private static let near = Rank(
        spines: CoverMath.spines(count: 26, widths: 14...36, heights: 150...220, flagEvery: 5, seed: 20260905),
        speed: 150, opacity: 1, base: 13
    )
    private static let far = Rank(
        spines: CoverMath.spines(count: 30, widths: 10...22, heights: 92...138, flagEvery: nil, seed: 77),
        speed: 46, opacity: 0.28, base: 43
    )

    static let flaggedCount = near.spines.filter(\.flagged).count

    var body: some View {
        TimelineView(.animation(paused: !moving)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                draw(Self.far, in: ctx, size: size, t: t)
                draw(Self.near, in: ctx, size: size, t: t)
                // The shelf board under both ranks.
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: size.height - 13, width: size.width, height: 3), cornerRadius: 2),
                         with: .color(Color.ink))
            }
        }
        .overlay(alignment: .top) { if reading { readingRule } }
        .overlay(alignment: .leading) { edgeFade(.leading) }
        .overlay(alignment: .trailing) { edgeFade(.trailing) }
        .clipped()
        .accessibilityHidden(true)
    }

    /// The shelf moves; the reader does not.
    private var readingRule: some View {
        Rectangle()
            .fill(Color.ink)
            .frame(height: 2)
            .overlay(alignment: .bottomTrailing) {
                Text("reading")
                    .font(.geistMono(10, .medium))
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.onInk)
                    .fixedSize()
                    .padding(.horizontal, 7)
                    .padding(.top, 3)
                    .padding(.bottom, 2)
                    .background(Color.ink, in: UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                    .offset(y: -2)
                    .padding(.trailing, 48)
            }
            .padding(.top, 104)
    }

    private func edgeFade(_ edge: HorizontalAlignment) -> some View {
        LinearGradient(colors: [Color.paper, Color.paper.opacity(0)],
                       startPoint: edge == .leading ? .leading : .trailing,
                       endPoint: edge == .leading ? .trailing : .leading)
            .frame(width: 40)
    }

    private func draw(_ rank: Rank, in ctx: GraphicsContext, size: CGSize, t: TimeInterval) {
        var ctx = ctx
        ctx.opacity = rank.opacity
        // One layer per rank, so a spine and its bands fade together.
        ctx.drawLayer { layer in
            let base = size.height - rank.base
            // One cell scrolls fully out, then repeats — so the loop has no seam.
            var x = -CGFloat((t * rank.speed).truncatingRemainder(dividingBy: rank.cellWidth))
            while x < size.width {
                for spine in rank.spines {
                    let w = CGFloat(spine.width), h = CGFloat(spine.height)
                    defer { x += w }
                    guard x + w > 0, x < size.width else { continue }

                    let flagged = reading && spine.flagged
                    let rect = CGRect(x: x, y: base - h - (flagged ? 6 : 0), width: w, height: h)
                    let shape = Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: 2, topTrailing: 2))
                    layer.fill(shape, with: .color(Self.palette[spine.colour]))
                    // A soft inner edge, then head and tail bands — what makes
                    // a coloured bar read as a spine.
                    layer.fill(shape, with: .linearGradient(Gradient(colors: [.white.opacity(0.12), .black.opacity(0.14)]),
                                                            startPoint: CGPoint(x: rect.minX, y: 0),
                                                            endPoint: CGPoint(x: rect.maxX, y: 0)))
                    for y in [rect.minY + 13, rect.maxY - 17] {
                        layer.fill(Path(CGRect(x: rect.minX, y: y, width: w, height: 1)), with: .color(.white.opacity(0.24)))
                    }
                    if flagged {
                        layer.fill(Path(roundedRect: CGRect(x: rect.midX - 4, y: rect.minY - 13, width: 8, height: 8), cornerRadius: 2),
                                   with: .color(Color.ink))
                    }
                }
            }
        }
    }
}

/// One spine off the shelf, for the deck's neighbours and the end of the shelf.
struct JazySpine: View {
    let colour: Int

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
        shape
            .fill(JazyShelfWall.palette[colour % JazyShelfWall.palette.count])
            .overlay(LinearGradient(colors: [.white.opacity(0.12), .black.opacity(0.14)], startPoint: .leading, endPoint: .trailing))
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.24)).frame(height: 1).padding(.top, 13) }
            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.24)).frame(height: 1).padding(.bottom, 16) }
            .clipShape(shape)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Pip draws on a fixed 40×44 canvas; this scales him to `width`.
    func pipSized(_ width: CGFloat) -> some View {
        scaleEffect(width / 40).frame(width: width, height: width * 1.1)
    }
}

// MARK: - The mark

/// The PaperBoxd mark, traced from `public/paperboxd.svg` (viewBox 276.08×199.6).
struct PaperBoxdMark: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 276.08, rect.height / 199.6)
        let dx = (rect.width - 276.08 * s) / 2, dy = (rect.height - 199.6 * s) / 2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: dx + x * s, y: dy + y * s) }

        var path = Path()
        // Outer body: the two overlapping rounded boxes, as one silhouette.
        path.move(to: p(200.95, 79.8))
        path.addCurve(to: p(204.01, 67.11), control1: p(202.97, 75.7), control2: p(204.01, 71.46))
        path.addCurve(to: p(167.39, 39.17), control1: p(204.01, 50.76), control2: p(192.38, 39.17))
        path.addLine(to: p(111.71, 39.17))
        path.addCurve(to: p(50.46, 88.74), control1: p(66.48, 39.17), control2: p(50.46, 59.31))
        path.addCurve(to: p(110.62, 137.84), control1: p(50.46, 118.17), control2: p(66.23, 137.52))
        path.addLine(to: p(110.62, 142.58))
        path.addCurve(to: p(127.91, 159.87), control1: p(110.62, 153.82), control2: p(116.67, 159.87))
        path.addLine(to: p(189.72, 159.87))
        path.addCurve(to: p(239.72, 118.19), control1: p(224.07, 159.87), control2: p(239.72, 143.01))
        path.addCurve(to: p(200.95, 79.8), control1: p(239.72, 96.48), control2: p(223.38, 81.23))
        path.closeSubpath()

        // The two punched circles. They only read as holes under an even-odd
        // fill — draw this with `.fill(colour, style: FillStyle(eoFill: true))`.
        func hole(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) {
            let origin = p(cx - rx, cy - ry)
            path.addEllipse(in: CGRect(origin: origin,
                                       size: CGSize(width: rx * 2 * s, height: ry * 2 * s)))
        }
        hole(93.73, 95.67, 15.41, 14.63)
        hole(196.79, 132.77, 14.05, 13.33)
        return path
    }
}
