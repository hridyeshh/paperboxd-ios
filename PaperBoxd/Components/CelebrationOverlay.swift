import Combine
import SwiftUI

// Earned moments as one paper card over a veiled screen (AppCelebrations
// 01–03). Shelved rises, streak slams, level-up fades in; each fires the
// success haptic, holds 2.4 s or until tapped, and reduced motion fades.
//   .shelved  — the cover drops onto a shelf of spines
//   .streak   — the ember flame (its only use besides the streak chip) and N-1 → N
//   .levelUp  — the XP ring fills; the tier name comes from ReaderProgress

enum Celebration: Hashable {
    case shelved(shelf: BookDetailViewModel.LibraryShelf, title: String, author: String, coverURL: String?)
    case streak(days: Int)
    case levelUp(ReaderProgress)
}

@MainActor
final class CelebrationCenter: ObservableObject {
    static let shared = CelebrationCenter()
    @Published var current: Celebration?
    /// Moments that landed while another was playing (e.g. the streak after
    /// a shelved card). Played in order, one at a time.
    private var queue: [Celebration] = []

    private init() {}

    func show(_ celebration: Celebration) {
        if current == nil { current = celebration } else { queue.append(celebration) }
    }

    /// Ends `celebration` and starts the next queued one. Ignored unless it is
    /// the one playing, so a second mounted overlay (one under a
    /// fullScreenCover) finishing the same moment can't skip the next.
    func dismiss(_ celebration: Celebration) {
        guard current == celebration else { return }
        current = queue.isEmpty ? nil : queue.removeFirst()
    }

    // MARK: - Increment detection (streak / level)

    private var streakDayKey: String { "celebrated_streak_day" }
    private var levelKey: String { "celebrated_level" }

    /// Celebrate the first successful log of each UTC day (pages, or a book
    /// shelved). Keyed on the UTC day so repeat logs the same day don't re-fire,
    /// but a fresh day / first-ever log / streak reset all celebrate (a
    /// numeric-increase check missed those).
    func checkStreak(_ new: Int) {
        guard new > 0 else { return }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let today = cal.startOfDay(for: Date()).timeIntervalSince1970
        let d = UserDefaults.standard
        // 0 when unset — genuine UTC epoch start never lands here, so first log fires.
        guard d.double(forKey: streakDayKey) != today else { return }
        d.set(today, forKey: streakDayKey)
        show(.streak(days: new))
    }

    /// Celebrate when the user's level rises past the last one seen.
    func checkLevel(_ stats: LeaderboardEntry?) {
        guard let stats, stats.level > 0 else { return }
        let d = UserDefaults.standard
        let old = d.integer(forKey: levelKey)
        d.set(stats.level, forKey: levelKey)
        if old > 0, stats.level > old { show(.levelUp(ReaderProgress(entry: stats))) }
    }
}

// MARK: - Root overlay (mount once, above the tab bar)

struct CelebrationOverlayView: View {
    @ObservedObject private var center = CelebrationCenter.shared

    var body: some View {
        ZStack {
            if let c = center.current {
                CelebrationCard(celebration: c) { center.dismiss(c) }
                    .id(c) // restart the entrance if a new moment lands
            }
        }
    }
}

// MARK: - Card scaffold: veil, entrance, hold, close

private struct CelebrationCard: View {
    let celebration: Celebration
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var closing = false
    @State private var showOrder = false

    private enum Entrance { case rise, slam, fade }

    private var entrance: Entrance {
        if reduceMotion { return .fade }
        switch celebration {
        case .shelved: return .rise
        case .streak: return .slam
        case .levelUp: return .fade
        }
    }

    private var entranceAnimation: Animation {
        switch entrance {
        case .rise: return .cwOut(CW.d4)
        case .slam: return .bouncy(duration: 0.5, extraBounce: 0.1)
        case .fade: return .cwOut(CW.d3)
        }
    }

    var body: some View {
        let visible = shown && !closing
        ZStack {
            Color.paper.opacity(0.7)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
                .opacity(visible ? 1 : 0)

            VStack(spacing: 10) { content }
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.ink)
                .padding(EdgeInsets(top: 28, leading: 22, bottom: 22, trailing: 22))
                .frame(maxWidth: 420)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Color.line))
                .shadow(color: Color(rgb: 0x111110).opacity(0.2), radius: 22, y: 16) // sh-pop, no spread in SwiftUI
                .padding(.horizontal, 28)
                .opacity(visible ? 1 : 0)
                .offset(y: entrance == .rise && !visible ? 40 : 0)
                .scaleEffect(entrance == .slam && !visible ? 1.32 : 1)
                .accessibilityAddTraits(.isModal)
        }
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .sensoryFeedback(.success, trigger: shown)
        .sheet(isPresented: $showOrder, onDismiss: close) {
            if case .levelUp(let progress) = celebration {
                ProfileLevelSheet(progress: progress)
                    .presentationDetents([.large])
                    .presentationBackground(Color.surface)
            }
        }
        .task {
            withAnimation(entranceAnimation) { shown = true }
            try? await Task.sleep(for: .seconds(CW.d4 + 2.4))
            if !showOrder { close() }
        }
    }

    private func close() {
        guard !closing else { return }
        withAnimation(.cwOut(CW.d2)) { closing = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + CW.d2) { onDone() }
    }

    @ViewBuilder private var content: some View {
        switch celebration {
        case .shelved(let shelf, let title, let author, let coverURL):
            ShelvedCard(shelf: shelf, title: title, author: author, coverURL: coverURL, onDone: close)
        case .streak(let days):
            StreakCard(days: days)
        case .levelUp(let progress):
            LevelUpCard(progress: progress) { showOrder = true }
        }
    }
}

/// "+25 XP · Finish a book", from the app's XP table (never a made-up figure).
private func xpLine(_ action: String) -> String? {
    XPAction.all.first { $0.label == action }.map { "+\($0.xp) XP · \(action)" }
}

// MARK: - 01 Shelved: the cover drops onto a shelf of spines

private struct ShelvedCard: View {
    let shelf: BookDetailViewModel.LibraryShelf
    let title: String
    let author: String
    let coverURL: String?
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dropped = false
    @State private var stamped = false

    private var label: String {
        switch shelf {
        case .bookshelf: return "Shelved"
        case .tbr:       return "Want to read"
        case .read:      return "Read"
        }
    }
    private var sub: String {
        switch shelf {
        case .bookshelf: return "Added to your bookshelf"
        case .tbr:       return "Patience is literary"
        case .read:      return "Another spine on the shelf"
        }
    }
    private var xp: String? {
        switch shelf {
        case .read:      return xpLine("Finish a book")
        case .tbr:       return xpLine("Add to TBR")
        case .bookshelf: return nil
        }
    }

    // Board spines: x, height, palette colour.
    private static let spines: [(x: CGFloat, h: CGFloat, c: UInt32)] = [
        (14, 92, 0x4A3B5C), (34, 108, 0x7A5A3A), (54, 84, 0x34506B), (168, 100, 0x3E5641), (188, 88, 0x6B3A3A),
    ]

    var body: some View {
        Text(label).cw(.label).foregroundStyle(Color.muted)

        ZStack(alignment: .bottomLeading) {
            ForEach(Self.spines, id: \.x) { s in
                UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                    .fill(Color(rgb: s.c))
                    .frame(width: 18, height: s.h)
                    .offset(x: s.x, y: -6)
            }
            BookCoverView(url: coverURL, width: 72, cornerRadius: CW.coverRadius, title: title, author: author)
                .overlay {
                    if shelf == .read {
                        Text("Finished")
                            .font(.geistMono(10, .semibold, relativeTo: .caption2))
                            .tracking(1.2)
                            .textCase(.uppercase)
                            .foregroundStyle(Color.ink)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.ink, lineWidth: 1.5))
                            .rotationEffect(.degrees(stamped ? -9 : -16))
                            .scaleEffect(stamped ? 1 : 1.9)
                            .opacity(stamped ? 1 : 0)
                    }
                }
                .offset(x: 88, y: dropped ? -6 : -76)
                .rotationEffect(.degrees(dropped ? 0 : -6))
                .opacity(dropped ? 1 : 0)
            Capsule().fill(Color.ink).frame(height: 6)
        }
        .frame(width: 220, height: 150, alignment: .bottomLeading)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { dropped = true; stamped = true; return }
            withAnimation(.bouncy(duration: CW.d4).delay(0.12)) { dropped = true }
            withAnimation(.bouncy(duration: CW.d4).delay(0.12 + CW.d4)) { stamped = true }
        }

        Text(sub).cw(.title2)
        Text(author.isEmpty ? title : "\(title) — \(author)")
            .cw(.callout).foregroundStyle(Color.muted)
        if let xp { Text(xp).cw(.label).foregroundStyle(Color.muted) }

        Button("Done", action: onDone)
            .buttonStyle(CWButtonStyle(kind: .ink, size: .lg, fullWidth: true))
            .padding(.top, 8)
    }
}

// MARK: - 02 Streak: ember flame, the count steps N-1 → N, the week

private struct StreakCard: View {
    let days: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count: Int

    init(days: Int) {
        self.days = days
        _count = State(initialValue: max(0, days - 1))
    }

    /// The last seven days ending today; a streak of N means the last N were logged.
    private var week: [(letter: String, on: Bool, today: Bool)] {
        let cal = Calendar.current
        let letters = cal.veryShortWeekdaySymbols
        return (0..<7).map { i in
            let ago = 6 - i
            let day = cal.date(byAdding: .day, value: -ago, to: Date()) ?? Date()
            return (letters[cal.component(.weekday, from: day) - 1], ago < days, ago == 0)
        }
    }

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: 72))
            .foregroundStyle(Color.ember)
            .symbolEffect(.breathe, isActive: !reduceMotion)
            .frame(width: 88, height: 88)
            .accessibilityHidden(true)

        Text("\(count)")
            .font(.geistMono(64, .semibold, relativeTo: .largeTitle))
            .tracking(-3.2)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(count)))
            .onAppear {
                guard count != days else { return }
                withAnimation(.cwOut(CW.d4).delay(reduceMotion ? 0 : 0.5)) { count = days }
            }

        Text("Day streak").cw(.label).foregroundStyle(Color.muted)
        StatusPill(text: "+1 · Streak kept", ink: true)
        if let bonus = xpLine("\(days)-day streak") {
            Text(bonus).cw(.label).foregroundStyle(Color.muted)
        }

        HStack(spacing: 8) {
            ForEach(Array(week.enumerated()), id: \.offset) { _, d in
                VStack(spacing: 4) {
                    Circle()
                        .fill(d.today ? Color.ember : (d.on ? Color.ink : Color.surface2))
                        .frame(width: 26, height: 26)
                    Text(d.letter)
                        .font(.geistMono(10, .medium, relativeTo: .caption2))
                        .foregroundStyle(Color.muted)
                }
            }
        }
        .padding(.top, 8)
        .accessibilityHidden(true)

        Text("Read every day").cw(.callout).foregroundStyle(Color.muted)
    }
}

// MARK: - 03 Level up: the XP ring fills, seven tiers from ReaderProgress

private struct LevelUpCard: View {
    let progress: ReaderProgress
    let onSeeOrder: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fill: CGFloat = 0

    /// "Avid Reader → Bibliophile" only when this level starts a new tier.
    private var tierChange: String? {
        let old = ReaderProgress.name(for: progress.level - 1)
        return progress.level > 1 && old != progress.name ? "\(old) → \(progress.name)" : nil
    }

    var body: some View {
        Text("The Reading Order").cw(.label).foregroundStyle(Color.muted)

        ZStack {
            Circle().stroke(Color.surface3, lineWidth: 9)
            Circle()
                .trim(from: 0, to: fill)
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 9, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            Text("\(progress.level)")
                .font(.geistMono(40, .semibold, relativeTo: .largeTitle))
                .monospacedDigit()
        }
        .frame(width: 111, height: 111) // 120 outside, 9 pt ring
        .padding(4.5)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { fill = 1 } else { withAnimation(.cwOut(1.2)) { fill = 1 } }
        }

        Text("Level \(progress.level) reached").cw(.title2)
        Text("\(progress.name) · \(progress.totalXP.formatted()) XP")
            .cw(.callout).foregroundStyle(Color.muted)
        if let tierChange { Text(tierChange).cw(.label).foregroundStyle(Color.muted) }
        Text("Where pages turn into prestige.").cw(.footnote).foregroundStyle(Color.muted)

        Button("See the reading order", action: onSeeOrder)
            .buttonStyle(CWButtonStyle(kind: .ink, size: .lg, fullWidth: true))
            .padding(.top, 6)
    }
}
