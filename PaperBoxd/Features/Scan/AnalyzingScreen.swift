import SwiftUI
import Combine

/// 02 — Analyzing (AppScanAnalyzing). The wait shows its work: a turning graph,
/// real source counts, the steps being taken. Or you play: the game slides up
/// over it, and when the score lands it waits in a native sheet while the game
/// keeps running.
///
/// `book == nil` → still scoring. `book != nil` → done (reveal available).
struct AnalyzingScreen: View {
    let book: ScanResult?
    /// Title resolved at scan time (before the score lands), so the header shows the
    /// real book instead of a placeholder while the backend works.
    let pendingTitle: String?
    let error: String?
    /// True when `error` is the free-scan-quota 403 — shows a dedicated exhausted
    /// layout (no game, no retry) instead of the generic error view.
    var exhausted: Bool = false
    let onReveal: () -> Void
    let onRetry: () -> Void
    var onBack: () -> Void = {}
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPaywall = false
    @State private var gameOpen = false
    @State private var popupDismissed = false
    @State private var revealAfterSheet = false
    @State private var sheetHeight: CGFloat = 320
    @State private var liveIdx = 0
    @State private var started = Date()
    @State private var elapsed: TimeInterval?

    private var done: Bool { book != nil }

    private let reading = [
        "pulling r/books + r/suggestmeabook",
        "weighting reviews by reader similarity",
        "cross-referencing your rated books",
        "checking friends who shelved this",
        "scoring genre / pacing / depth for you",
    ]
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    /// Real source cells once the score lands; rolling digits while still scoring.
    private var sources: [(value: Int?, label: String, digits: Int)] {
        [(book?.readersCount, "Readers", 5),
         (book?.communityRatings, "Ratings", 4),
         (book?.shelfCount, "Your shelf", 2)]
    }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()

            if let error, exhausted {
                exhaustedView(error)
            } else if let error {
                errorView(error)
            } else {
                analysis
                if gameOpen {
                    ScanGameHost(onClose: { withAnimation(.cwOut(CW.d4)) { gameOpen = false } })
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                        .zIndex(2)
                }
            }
        }
        .onReceive(tick) { _ in
            guard !done, liveIdx < reading.count - 1 else { return }
            withAnimation(.easeInOut(duration: 0.2)) { liveIdx += 1 }
        }
        .onChange(of: done) { _, isDone in
            if isDone { elapsed = Date().timeIntervalSince(started) }
        }
        .onChange(of: error) { _, newError in
            // Try again: the same ISBN is scored afresh.
            if newError == nil { started = Date(); elapsed = nil; liveIdx = 0; popupDismissed = false }
        }
    }

    // MARK: - Analysis

    private var analysis: some View {
        VStack(spacing: 0) {
            statusBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    bookRow.padding(.top, 14)
                    orbCard.padding(.top, 14)
                    liveLine.padding(.top, 10)
                    sourceCells.padding(.top, 8)
                    stepLog.padding(.top, 16)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 16)
            }
            bottomAction
        }
        .sheet(isPresented: resultsSheet, onDismiss: {
            if revealAfterSheet { onReveal() }
        }) { resultsReady }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            LiveDot()
            Group {
                Text(done ? "Analysis · Complete" : "Analyzing").foregroundStyle(Color.ink)
                Spacer()
                Text(statusRight).foregroundStyle(Color.muted)
            }
            .cw(.label)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .frame(minHeight: 48)
        .padding(.leading, CW.gutter)
        .padding(.trailing, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    /// The real time the score took, once it's in.
    private var statusRight: String {
        guard done, let elapsed else { return "For you" }
        return String(format: "%04.1fs", elapsed)
    }

    private var bookRow: some View {
        HStack(spacing: 12) {
            if let book {
                BookCoverView(url: book.coverURL, width: 40, cornerRadius: 0, title: book.title, author: book.author)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    bookTitle(book.title)
                    Text(book.author).cw(.label).foregroundStyle(Color.muted)
                }
            } else {
                RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .frame(width: 40, height: 60)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    bookTitle(pendingTitle ?? "Scoring your scan")
                    HStack(spacing: 8) {
                        PBSpinner(size: 12)
                        Text("scoring for you").cw(.label).foregroundStyle(Color.muted)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func bookTitle(_ title: String) -> some View {
        Text(title)
            .font(.geist(18, .semibold, relativeTo: .title3))
            .tracking(-0.29)
            .foregroundStyle(Color.ink)
            .lineLimit(2)
    }

    private var orbCard: some View {
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return ScanOrbView(done: done, size: 196)
            .frame(maxWidth: .infinity)
            .frame(height: 232)
            .background(Color.surface, in: shape)
            .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
            .overlay(alignment: .topLeading) { corner("NODES·132") }
            .overlay(alignment: .topTrailing) { corner("GRAPH·3D") }
            .overlay(alignment: .bottomTrailing) { corner(done ? "DONE" : "LIVE") }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // a fixed 196 pt figure
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(done ? "Analysis complete" : "Reading the sources")
    }

    private func corner(_ text: String) -> some View {
        Text(text)
            .font(.geistMono(9, .medium))
            .tracking(0.9)
            .foregroundStyle(Color.muted)
            .padding(12)
    }

    private var liveLine: some View {
        HStack(spacing: 0) {
            Text("> ").foregroundStyle(Color.muted)
            Text(done ? "cross-referenced — building your match" : reading[liveIdx])
                .foregroundStyle(Color.ink)
                .contentTransition(.opacity)
            BlockCaret().padding(.leading, 2)
            Spacer(minLength: 0)
        }
        .font(.geistMono(12, relativeTo: .caption))
        .frame(minHeight: 26)
        .accessibilityElement(children: .combine)
    }

    private var sourceCells: some View {
        let font = Font.geistMono(21, .semibold, relativeTo: .title3)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 10) {
            ForEach(sources.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 4) {
                    if let value = sources[i].value {
                        CountUpText(target: value, duration: reduceMotion ? 0 : 1.0, font: font)
                    } else if reduceMotion {
                        Text("—").font(font).foregroundStyle(Color.muted)
                    } else {
                        RollingNumber(font: font, digits: sources[i].digits)
                    }
                    Text(sources[i].label).cw(.label).foregroundStyle(Color.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .padding(.horizontal, 10)
                .background(Color.surface, in: shape)
                .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var stepLog: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(reading.indices, id: \.self) { i in
                let on = !done && i == liveIdx
                let ok = done || i < liveIdx
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Text(ok ? "✓" : on ? "▸" : "·").frame(width: 14, alignment: .leading)
                    Text(reading[i])
                }
                .font(.geistMono(12, on ? .semibold : .regular, relativeTo: .caption))
                .foregroundStyle(ok ? Color.ink2 : on ? Color.ink : Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var bottomAction: some View {
        VStack(spacing: 10) {
            if done {
                Button(action: onReveal) {
                    HStack(spacing: 8) { Text("See your match score"); Image(systemName: "arrow.right") }
                }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            } else {
                Button { withAnimation(.cwOut(CW.d4)) { gameOpen = true } } label: {
                    HStack(spacing: 8) { Image(systemName: "play.fill"); Text("Play a game while you wait") }
                }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            }
            Text(done ? "Ready · tap to reveal" : "Est ~15s · no need to wait")
                .cw(.label)
                .foregroundStyle(Color.muted)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(Color.paper)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    // MARK: - Results ready (native sheet over whatever is open)

    /// Up once when the score lands; Keep playing or a tap outside dismisses it
    /// for good.
    private var resultsSheet: Binding<Bool> {
        Binding(get: { done && !popupDismissed }, set: { if !$0 { popupDismissed = true } })
    }

    private var resultsReady: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                LiveDot()
                Text("Results ready").cw(.label).foregroundStyle(Color.ink)
            }
            Text("Your match score is in.")
                .cw(.title1)
                .foregroundStyle(Color.ink)
                .padding(.top, 10)
            Text("\(book?.title ?? "Your book") read against your shelf. Your game keeps going — pick it up whenever.")
                .cw(.callout)
                .foregroundStyle(Color.ink2)
                .padding(.top, 8)
            Button {
                revealAfterSheet = true
                popupDismissed = true
            } label: {
                HStack(spacing: 8) { Text("See your score"); Image(systemName: "arrow.right") }
            }
            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            .padding(.top, 18)
            Button("Keep playing") { popupDismissed = true }
                .buttonStyle(CWButtonStyle(kind: .plain, fullWidth: true))
                .padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 8)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    // MARK: - Exhausted (free-scan quota used up) and failed

    private func exhaustedView(_ message: String) -> some View {
        stopped(icon: "hourglass", title: message,
                message: "Free readers get 3 scans a month. Plus makes it unlimited.") {
            Button("Get Plus") { showPaywall = true }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            HStack(spacing: 8) {
                Button("Back", action: onBack).buttonStyle(CWButtonStyle(kind: .plain, size: .sm))
                Button("Close", action: onClose).buttonStyle(CWButtonStyle(kind: .plain, size: .sm))
            }
        }
        .sheet(isPresented: $showPaywall) {
            // The scan flow sits over Ask Jazy, so closing it is "Ask Jazy now".
            PlusPaywallView(feature: .scan,
                            onUnlocked: { showPaywall = false; onRetry() },
                            onDismiss: { showPaywall = false },
                            onAskJazy: { showPaywall = false; onClose() })
        }
    }

    private func errorView(_ message: String) -> some View {
        stopped(icon: "exclamationmark.triangle", title: message, message: nil) {
            Button("Try again", action: onRetry)
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            Button("Close", action: onClose)
                .buttonStyle(CWButtonStyle(kind: .plain, size: .sm))
        }
    }

    private func stopped<Actions: View>(icon: String, title: String, message: String?,
                                        @ViewBuilder actions: () -> Actions) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundStyle(Color.ink)
                .accessibilityHidden(true)
            Text(title)
                .font(.geist(20, .semibold, relativeTo: .title3))
                .tracking(-0.4)
                .foregroundStyle(Color.ink)
            if let message {
                Text(message).font(.geist(14, relativeTo: .subheadline)).foregroundStyle(Color.ink2)
            }
            actions()
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
