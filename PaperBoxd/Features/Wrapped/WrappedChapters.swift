import SwiftUI

// Monthly Wrapped as a numbered paperback ("Editions", boards W2–W14): the month
// prints in a pair of inks picked from its top shelf (a deep and a bright, on
// warm stock; pages swap which one is the ground), every graphic is a book
// object drawn from the reader's own data, and the pages turn. The player is
// `StoryPlayer`; chapters the month can't fill are skipped.

/// The volume every chapter shares: the month, its inks and number, and
/// whether it is still being written.
struct WrappedVolume {
    let w: Wrapped
    let ink: StoryInk
    let issue: Int?
    /// nil once the month is over.
    let daysLeft: Int?
    /// Five stars prints on a tint of its own cover.
    let tint: StoryGround

    init(w: Wrapped, covers: [String: UIImage]) {
        self.w = w
        ink = StoryInk.forShelf(w.genres.first?.name ?? "")
        issue = StoryMath.issue(w.month)
        daysLeft = issue.flatMap { m in Int(w.year).flatMap { StoryMath.daysLeft(month: m, year: $0) } }
        if let t = w.topRated {
            let cover = covers[t.cover].map { CoverTint.from($0, title: t.title) } ?? CoverTint.fallback(title: t.title)
            tint = .tint(cover)
        } else {
            tint = .ink
        }
    }

    /// "No. 08"
    var no: String { issue.map { String(format: "No. %02d", $0) } ?? "" }
    var nextNo: String { issue.map { String(format: "No. %02d", $0 % 12 + 1) } ?? "" }
    /// The running head: "Paperboxd Monthly · No. 08".
    var label: String { ["Paperboxd Monthly", no].filter { !$0.isEmpty }.joined(separator: " · ") }
    var isOpen: Bool { daysLeft != nil }
}

extension StoryGround {
    /// A cover's own colour as a ground: a light cover pushed light under ink
    /// text, anything else pushed deep under paper text.
    static func tint(_ t: CoverTint) -> StoryGround {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(t.color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let light = t.tone == .ink
        // Greys stay grey; colours keep their hue at a saturation that prints well.
        let sat = s < 0.12 ? s : light ? min(s, 0.55) : min(max(s, 0.35), 0.75)
        return StoryGround(bg: Color(hue: h, saturation: sat, brightness: light ? 0.9 : 0.27),
                           fg: light ? StoryGround.ink.bg : StoryGround.paper.bg, dark: !light)
    }
}

/// What a chapter can ask WrappedView for.
struct WrappedActions {
    var next: () -> Void = {}
    var share: (WrappedShare) -> Void = { _ in }
    var fuse: () -> Void = {}
}

/// What gets drawn into a share image.
enum WrappedShare: Identifiable, Equatable {
    case page(Int)
    case readerCard
    /// 0 the month's bright, 1 stock, 2 its deep.
    case backCover(Int)

    var id: String {
        switch self {
        case .page(let i): "page-\(i)"
        case .readerCard: "card"
        case .backCover(let s): "back-\(s)"
        }
    }
}

struct WrappedChapter: Identifiable {
    let id: String
    let ground: StoryGround
    var holds = false
    var shareable = true
    let content: (WrappedVolume, WrappedActions) -> AnyView

    /// Grounds as the Duotone board draws them: the cover on the deep, pages on the
    /// bright, the streak on stock; the rest keep their old roles (ink → deep,
    /// paper → stock, the month's ink → bright) and the quiz moves to stock, so no
    /// two pages in a row share a ground.
    static func all(for v: WrappedVolume) -> [WrappedChapter] {
        let w = v.w, deep = v.ink.deepGround, bright = v.ink.brightGround, stock = v.ink.stockGround
        var c: [WrappedChapter] = [
            .init(id: "cover", ground: deep) { v, _ in AnyView(CoverChapter(v: v)) },
            .init(id: "pages", ground: bright) { v, _ in AnyView(PagesChapter(v: v)) },
        ]
        if w.genres.count >= 3 {
            c.append(.init(id: "quiz", ground: stock, holds: true, shareable: false) { v, _ in AnyView(QuizChapter(v: v)) })
        }
        if !w.genres.isEmpty { c.append(.init(id: "shelf", ground: deep) { v, _ in AnyView(ShelfChapter(v: v)) }) }
        if let a = w.authors.first, a.pages > 0 { c.append(.init(id: "author", ground: stock) { v, _ in AnyView(MostReadChapter(v: v)) }) }
        if w.rhythm.hours.contains(where: { $0 > 0 }) { c.append(.init(id: "hours", ground: deep) { v, _ in AnyView(HoursChapter(v: v)) }) }
        if w.streak.days > 0 { c.append(.init(id: "streak", ground: stock) { v, _ in AnyView(StreakChapter(v: v)) }) }
        if w.topRated != nil { c.append(.init(id: "five-stars", ground: v.tint) { v, _ in AnyView(FiveStarsChapter(v: v)) }) }
        if w.abandoned != nil { c.append(.init(id: "got-away", ground: deep) { v, _ in AnyView(GotAwayChapter(v: v)) }) }
        if w.rank.readers > 1 { c.append(.init(id: "rank", ground: bright) { v, _ in AnyView(RankChapter(v: v)) }) }
        c.append(.init(id: "card", ground: deep, holds: true, shareable: false) { AnyView(ReaderCardChapter(v: $0, act: $1)) })
        if !w.dare.title.isEmpty { c.append(.init(id: "dare", ground: stock) { v, _ in AnyView(DareChapter(v: v)) }) }
        c.append(.init(id: "back-cover", ground: deep, holds: true, shareable: false) { AnyView(BackCoverChapter(v: $0, act: $1)) })
        c.append(.init(id: "outro", ground: bright, shareable: false) { AnyView(OutroChapter(v: $0, act: $1)) })
        return c
    }
}

private func storyBooks(_ books: [Wrapped.Book]) -> [StoryBook] {
    books.map { StoryBook(id: $0.id, url: $0.cover, title: $0.title, author: $0.author) }
}

private func hoursMeta(_ w: Wrapped) -> String {
    w.totals.estimatedHours > 0 ? "~\(w.totals.estimatedHours) hours" : "~\(w.totals.estimatedMinutes) minutes"
}

/// A 1 pt rule at 35%.
private struct StoryRule: View {
    var opacity = 0.35
    var body: some View { Rectangle().frame(height: 1).opacity(opacity).accessibilityHidden(true) }
}

// MARK: - W2 Cover

private struct CoverChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Paperboxd Monthly")
                Spacer()
                Text([v.no, w.year].filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .storyKicker()
            StoryRule().padding(.top, 10)
            FitText(text: w.month, max: 112).foregroundStyle(v.ink.bright).padding(.top, 26).storyEnter(.rise)
            Text(line).storyLine(20).padding(.top, 16).storyEnter(.rise, delay: 0.22)
            Spacer(minLength: 10)
            if !w.books.isEmpty {
                CoverBand(books: storyBooks(w.books))
                    .frame(width: 662)
                    .rotationEffect(.degrees(-7))
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .frame(height: 250)
                    .clipped()
                    .padding(.horizontal, -24)
            }
            Spacer(minLength: 10)
            Text("by \(w.reader.name)").storyBold(27)
            Text("\(w.totals.books) \(StoryMath.plural(w.totals.books, "book")) · \(w.totals.pages.formatted()) pages · \(hoursMeta(w))")
                .storyKicker().padding(.top, 8)
        }
    }

    /// "Nine books. One very specific mood." While the month is open, "so far".
    private var line: String {
        let w = v.w
        let count = w.totals.books > 0
            ? "\(StoryMath.Spell(w.totals.books)) \(StoryMath.plural(w.totals.books, "book"))"
            : "\(w.totals.pages.formatted()) pages"
        let mood = (w.genres.first?.pct ?? 0) >= 35 ? "One very specific mood." : "A little of everything."
        return v.isOpen ? "\(count) so far. \(mood)" : "\(count). \(mood)"
    }
}

// MARK: - W3 Pages

private struct PagesChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w
        let pile = StoryMath.pile(w.totals.pages)
        VStack(alignment: .leading, spacing: 0) {
            Text("The pages").storyKicker()
            Text("You turned").storyLine(24).padding(.top, 18)
            FitCount(value: w.totals.pages, max: 136).padding(.top, 16)
            Text("pages in \(w.month).").storyBold(26).padding(.top, 16)
            Spacer(minLength: 10)
            PagePile(pile: pile, ink: v.ink)
            ShelfPlank().padding(.top, 3)
            Text(StoryMath.pileLine(pile)).storyLine(18).padding(.top, 16)
            HStack(alignment: .top, spacing: 12) {
                meta("Biggest day", "\(w.totals.biggestDayPages) pp")
                meta("Sittings", w.totals.sessions.formatted())
                if w.totals.estimatedHours > 0 {
                    meta("Hours", "~\(w.totals.estimatedHours)")
                } else {
                    meta("Minutes", "~\(w.totals.estimatedMinutes)")
                }
            }
            .padding(.top, 18)
        }
    }

    private func meta(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).storyKicker()
            Text(value).font(.geist(20, .bold, relativeTo: .title3)).tracking(-0.4).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The month's pages as a pile of one well-known book, spines out, dropping in.
/// It sits on the bright: deep slabs and stock slabs, the part-read copy a keyline.
private struct PagePile: View {
    let pile: StoryMath.Pile
    let ink: StoryInk

    private static let insets: [(CGFloat, CGFloat)] = [(0, 18), (16, 4), (6, 12), (20, 0)]

    var body: some View {
        let stock = StoryGround.paper.bg
        let copies = min(pile.copies, 4)
        VStack(spacing: 3) {
            if pile.remainder > 0 {
                let f = Double(pile.remainder) / Double(pile.pages)
                GeometryReader { g in
                    BookSlab(title: pile.copies == 0 ? pile.title : "+ \(pile.remainder.formatted())",
                             detail: pile.copies == 0 ? "\(pile.remainder) of \(pile.pages) pp" : "pages",
                             fill: .clear, text: ink.deep, stroke: ink.deep, height: pile.copies == 0 ? 46 : 24)
                        .frame(width: g.size.width * (pile.copies == 0 ? max(0.55, f) : min(0.9, max(0.48, f))))
                        .padding(.leading, 12)
                }
                .frame(height: pile.copies == 0 ? 46 : 24)
                .storyEnter(.drop, delay: 0.5 + Double(copies) * 0.16)
            }
            ForEach((0..<copies).reversed(), id: \.self) { i in
                let even = i % 2 == 0
                BookSlab(title: pile.title, detail: "\(pile.pages.formatted()) pp",
                         fill: even ? ink.deep : stock, text: even ? ink.bright : ink.deep,
                         stroke: !even && ink.light ? ink.deep : nil)
                    .padding(.leading, Self.insets[i].0)
                    .padding(.trailing, Self.insets[i].1)
                    .storyEnter(.drop, delay: 0.5 + Double(i) * 0.16)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - W4 Pop quiz

private struct QuizChapter: View {
    let v: WrappedVolume

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Int?

    private static let heights: [CGFloat] = [266, 288, 244]

    var body: some View {
        let w = v.w
        let slots = StoryMath.quizSlots(seed: w.month + w.year)
        let answer = slots.firstIndex(of: 0) ?? 0
        let top = w.genres[0]
        VStack(alignment: .leading, spacing: 0) {
            Text("Pop quiz").storyKicker()
            Text("Which shelf did you live on in \(w.month)?").storyDisplay(40).padding(.top, 16)
            Spacer(minLength: 10)
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(0..<3, id: \.self) { slot in
                    spine(slot, genre: w.genres[slots[slot]].name, isAnswer: slot == answer)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 318, alignment: .bottom)
            ShelfPlank()
            ZStack(alignment: .topLeading) {
                if let picked {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(picked == answer ? "Knew it." : "Close. It was \(top.name).").storyDisplay(32)
                        Text("\(top.pct)% of your pages were \(top.name).").storyLine(18)
                    }
                    .transition(.opacity.combined(with: .offset(y: 8)))
                } else {
                    Text("Tap a spine. The story waits for you.").storyLine(18).opacity(0.8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .padding(.top, 18)
        }
        .sensoryFeedback(trigger: picked) { _, new in new == nil ? nil : new == answer ? .success : .error }
    }

    /// On stock: a deep spine, a bright one (keylined when the bright is light), an outline.
    private func spine(_ slot: Int, genre: String, isAnswer: Bool) -> some View {
        let ink = v.ink
        let done = picked != nil
        let fills: [Color] = [ink.deep, ink.bright, .clear]
        let texts: [Color] = [StoryGround.paper.bg, ink.deep, ink.deep]
        let strokes: [Color?] = [nil, ink.light ? ink.deep : nil, ink.deep]
        return Button {
            guard picked == nil else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.42)) { picked = slot }
        } label: {
            Spine(label: genre, fill: fills[slot], text: texts[slot], width: 100, height: Self.heights[slot],
                  stroke: strokes[slot], font: .geist(22, .bold), rulesTop: 12)
                .overlay(alignment: .top) {
                    if done, isAnswer {
                        Image(systemName: "checkmark")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundStyle(ink.bright)
                            .frame(width: 40, height: 40)
                            .background(ink.deep, in: Circle())
                            .offset(y: -20)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
        }
        .buttonStyle(.plain)
        .offset(y: done && isAnswer ? -34 : 0)
        .rotationEffect(.degrees(picked == slot && !isAnswer ? 12 : 0), anchor: .bottomTrailing)
        .opacity(done && !isAnswer && picked != slot ? 0.4 : 1)
        .accessibilityLabel(genre)
        .accessibilityValue(done ? (isAnswer ? "Your top shelf" : picked == slot ? "Not this one" : "") : "")
        .accessibilityHint(done ? "" : "Guess this shelf")
    }
}

// MARK: - W5 The shelf

private struct ShelfChapter: View {
    let v: WrappedVolume

    private static let heights: [CGFloat] = [262, 214, 238, 196, 224]

    var body: some View {
        let w = v.w
        let top = w.genres[0]
        VStack(alignment: .leading, spacing: 0) {
            Text("The shelf").storyKicker()
            FitCount(value: top.pct, suffix: "%", max: 172).foregroundStyle(v.ink.bright).padding(.top, 30)
            Text("\(top.name).").storyDisplay(40).padding(.top, 18)
            Spacer(minLength: 10)
            shelf(Array(w.genres.prefix(5)))
            ShelfPlank()
            if let line { Text(line).storyLine(18).padding(.top, 18) }
        }
    }

    private func shelf(_ gs: [Wrapped.Genre]) -> some View {
        // Two spines in a row in the same ink: the second is printed as a keyline.
        let inks = gs.map { StoryInk.forShelf($0.name) }
        var keyline = [Bool](repeating: false, count: gs.count)
        for i in gs.indices.dropFirst() where inks[i] == inks[i - 1] { keyline[i] = !keyline[i - 1] }
        return GeometryReader { g in
            let widths = StoryMath.shelfWidths(gs.map(\.pct), total: Double(g.size.width) - Double(gs.count - 1) * 4, min: 29)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(gs.enumerated()), id: \.offset) { i, genre in
                    let wide = widths[i] >= 48
                    Spine(label: genre.name, small: "\(genre.pct)%",
                          fill: keyline[i] ? .clear : inks[i].bright,
                          text: keyline[i] ? inks[i].bright : inks[i].deep,
                          width: widths[i], height: Self.heights[i],
                          stroke: keyline[i] ? inks[i].bright : nil,
                          font: wide ? .geist(widths[i] >= 120 ? 21 : widths[i] >= 80 ? 19 : 17, .bold) : .geistMono(11, .semibold),
                          smallFont: .geistMono(wide ? 11 : 9, .semibold))
                        .storyEnter(.drop, delay: 0.3 + Double(i) * 0.09)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
        .frame(height: 270)
        .accessibilityElement()
        .accessibilityLabel(gs.map { "\($0.name) \($0.pct)%" }.joined(separator: ", "))
    }

    /// "Then Literary Fiction, Magical Realism, Essays and a little Poetry."
    private var line: String? {
        let rest = v.w.genres.dropFirst().prefix(4).map(\.name)
        guard let last = rest.last else { return nil }
        if rest.count == 1 { return "Then a little \(last)." }
        return "Then \(rest.dropLast().joined(separator: ", ")) and a little \(last)."
    }
}

// MARK: - W6 Most read

private struct MostReadChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w
        let a = w.authors[0]
        let words = a.name.split(separator: " ", maxSplits: 1).map(String.init)
        let theirs = Array(w.books.filter { $0.author == a.name }.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text("Most read").storyKicker()
            VStack(alignment: .leading, spacing: 14) {
                FitText(text: words.first ?? a.name, max: 120).storyEnter(.rise)
                if words.count > 1 { FitText(text: words[1], max: 78).storyEnter(.rise, delay: 0.1) }
            }
            .padding(.top, 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(a.name)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(a.pages.formatted()) of your \(w.totals.pages.formatted()) pages. \(StoryMath.shareOfMonth(a.pages, of: w.totals.pages))")
                        .storyLine(19)
                    Text("\(a.books) \(StoryMath.plural(a.books, "book")) · \(a.pages.formatted()) pages").storyKicker()
                }
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !theirs.isEmpty {
                    ZStack(alignment: .bottomLeading) {
                        ForEach(Array(theirs.enumerated()), id: \.offset) { i, b in
                            StoryCover(url: b.cover, title: b.title, author: b.author, width: 118, deep: true)
                                .rotationEffect(.degrees([-10, 2, 11][i]))
                                .offset(x: [0, 30, 62][i], y: [-18, -8, 0][i])
                                .storyEnter(.rise, delay: 0.3 + Double(i) * 0.08)
                        }
                    }
                    .frame(width: 168, height: 260, alignment: .bottomLeading)
                    .padding(.trailing, -46)
                    .accessibilityHidden(true)
                }
            }
        }
    }
}

// MARK: - W7 The hours

private struct HoursChapter: View {
    let v: WrappedVolume

    var body: some View {
        let r = v.w.rhythm
        let peak = r.peak
            .replacingOccurrences(of: #"(\d)\s*(AM|PM)"#, with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "—", with: "–")
        VStack(alignment: .leading, spacing: 0) {
            Text("The hours").storyKicker()
            Spacer(minLength: 10)
            HourDial(hours: r.hours, accent: v.ink.bright)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 10)
            Text("\(r.label).").storyDisplay(58)
            Text(r.line).storyLine().padding(.top, 12)
            Text(["Peak \(peak)", r.pctAfterMidnight > 0 ? "\(r.pctAfterMidnight)% after midnight" : nil]
                .compactMap { $0 }.joined(separator: " · "))
                .storyKicker().padding(.top, 16)
        }
    }
}

// MARK: - W8 Streak

private struct StreakChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w, s = w.streak
        VStack(alignment: .leading, spacing: 0) {
            Text("Longest streak").storyKicker()
            FitCount(value: s.days, max: 250).padding(.top, 26)
            Text("\(StoryMath.plural(s.days, "day")) in a row.").storyBold(28).padding(.top, 18)
            Text(line).storyLine(18).padding(.top, 8)
            Spacer(minLength: 10)
            calendar
            ShelfPlank()
            HStack {
                Text("\(w.monthShort) 1")
                Spacer()
                Text("\(w.monthShort) \(s.calendar.count)")
            }
            .storyKicker()
            .padding(.top, 8)
            .accessibilityHidden(true)
            Text(record).storyKicker(1).padding(.top, 14)
        }
    }

    private var line: String {
        let s = v.w.streak
        if s.days == 1 { return "\(s.start). Every streak starts somewhere." }
        let then = s.broke.isEmpty ? (v.isOpen ? " Still going." : "") : " Then \(s.broke) happened."
        return "\(s.start) to \(s.end).\(then)"
    }

    private var record: String {
        let s = v.w.streak
        guard s.longestEver > s.days else { return "A new record." }
        let gap = s.longestEver - s.days
        return "Your record · \(s.longestEver) days. \(StoryMath.Spell(gap)) to go."
    }

    /// One spine a day; height is the pages read that day, the streak in the month's ink.
    private var calendar: some View {
        let s = v.w.streak
        let top = max(1, s.calendar.max() ?? 1)
        let biggest = s.calendar.indices.max { s.calendar[$0] < s.calendar[$1] }
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(s.calendar.enumerated()), id: \.offset) { i, p in
                let streak = s.isInStreak(i)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(p == 0 ? AnyShapeStyle(.foreground.opacity(0.15)) : streak ? AnyShapeStyle(v.ink.bright) : AnyShapeStyle(.foreground.opacity(0.32)))
                    .overlay {
                        if streak, p > 0, v.ink.light {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous).strokeBorder(.foreground, lineWidth: 1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: p > 0 ? max(6, 150 * CGFloat(p) / CGFloat(top)) : 3)
                    .storyEnter(.growY, delay: 0.25 + Double(i) * 0.022)
                    .overlay(alignment: .top) {
                        if i == biggest, p > 0 {
                            Text("\(p)p").font(.geistMono(10, .semibold)).fixedSize().offset(y: -18)
                                .storyEnter(.rise, delay: 0.95)
                        }
                    }
            }
        }
        .frame(height: 170, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel("Pages read each day; reading every day from \(s.start) to \(s.end)")
    }
}

// MARK: - W9 Five stars

private struct FiveStarsChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w
        if let t = w.topRated {
            VStack(alignment: .leading, spacing: 0) {
                Text(t.rating >= 5 ? "Five stars" : "Top rated").storyKicker()
                Spacer(minLength: 10)
                StoryCover(url: t.cover, title: t.title, author: t.author, width: 204, deep: true)
                    .rotationEffect(.degrees(-3))
                    .frame(maxWidth: .infinity)
                    .storyEnter(.rise)
                StoryStars(rating: t.rating)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
                    .storyEnter(.rise, delay: 0.25)
                Spacer(minLength: 10)
                if t.review.isEmpty {
                    Text("No review. Some books don't need one.").font(.geist(22, .medium, relativeTo: .title3)).tracking(-0.33)
                    Text("\(t.title) · \(t.date)").storyKicker().padding(.top, 14)
                } else {
                    Text("“\(t.review)”")
                        .font(.geist(22, .medium, relativeTo: .title3)).tracking(-0.33).lineSpacing(1.5)
                        .lineLimit(7).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    Text("\(w.reader.handle) on \(t.title) · \(t.date)").storyKicker().padding(.top, 14)
                }
            }
        }
    }
}

// MARK: - W10 The one that got away

private struct GotAwayChapter: View {
    let v: WrappedVolume

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var peeked = false

    var body: some View {
        if let a = v.w.abandoned {
            VStack(alignment: .leading, spacing: 0) {
                Text("The one that got away").storyKicker()
                Spacer(minLength: 10)
                ZStack(alignment: .topLeading) {
                    BookmarkShape()
                        .fill(v.ink.bright)
                        .frame(width: 34, height: 150)
                        .overlay(alignment: .top) {
                            Text("P. \(a.page)").font(.geistMono(12, .semibold)).tracking(1).fixedSize()
                                .foregroundStyle(v.ink.deep)
                                .rotationEffect(.degrees(90))
                                .offset(y: 38)
                        }
                        .offset(x: 112, y: peeked || still || reduceMotion ? -78 : -4)
                    StoryCover(url: a.cover, title: a.title, author: a.author, width: 176)
                        .saturation(0.6)
                }
                .frame(width: 176, height: 264, alignment: .topLeading)
                .padding(.top, 78)
                .frame(maxWidth: .infinity)
                .storyEnter(.rise)
                .accessibilityHidden(true)
                Spacer(minLength: 10)
                Text("Left on page \(a.page).").storyDisplay(48)
                Text(roast(a)).storyLine(18).padding(.top, 12)
                Text("\(a.pctRead)% in · started \(a.started) · last opened \(a.lastOpened)").storyKicker().padding(.top, 16)
            }
            .onAppear {
                guard !peeked else { return }
                withAnimation(.spring(duration: 0.7, bounce: 0.35).delay(0.7)) { peeked = true }
            }
        }
    }

    /// The backend's roast, minus the "You left it on page N." the headline already says.
    private func roast(_ a: Wrapped.Abandoned) -> String {
        let lead = "You left it on page \(a.page). "
        return a.roast.hasPrefix(lead) ? String(a.roast.dropFirst(lead.count)) : a.roast
    }
}

// MARK: - W11 Against everyone

private struct RankChapter: View {
    let v: WrappedVolume

    // ponytail: the backend sends a percentile, not a distribution, so the curve is
    // a fixed shape and only "you" is data.
    private static let curve: [CGFloat] = [6, 10, 16, 24, 34, 46, 60, 74, 86, 96, 100, 96, 88, 76, 62, 48, 36, 26, 18, 12, 8, 6, 4, 3]

    var body: some View {
        let w = v.w, r = w.rank
        VStack(alignment: .leading, spacing: 0) {
            Text("Against everyone").storyKicker()
            Spacer(minLength: 10)
            Text("Top").storyBold(46)
            FitText(text: "\(r.percentile)%", max: 240).padding(.top, 12).storyEnter(.rise)
            Spacer(minLength: 10)
            curve(StoryMath.rankBar(r.percentile))
                .padding(.top, 22)
            ShelfPlank()
            Text(StoryMath.brand(r.line)).storyLine(18).padding(.top, 18)
            Text("of \(r.readers.formatted()) readers in \(w.month)").storyKicker().padding(.top, 12)
        }
    }

    private func curve(_ me: Int) -> some View {
        GeometryReader { g in
            let bar = (g.size.width - 23 * 3) / 24
            let x = CGFloat(me) * (bar + 3) + bar / 2
            ZStack(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<24, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(.foreground.opacity(i == me ? 1 : 0.24))
                            .frame(height: Self.curve[i] * 1.3)
                            .storyEnter(.growY, delay: 0.2 + Double(i) * 0.02)
                    }
                }
                Rectangle().fill(.foreground).frame(width: 2, height: 146).offset(x: x - 1)
                Text("You").storyKicker(1).fontWeight(.semibold).fixedSize()
                    .position(x: min(max(x, 16), g.size.width - 16), y: -12)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
        .frame(height: 150)
        .accessibilityElement()
        .accessibilityLabel("You are in the top \(v.w.rank.percentile)% of readers this month")
    }
}

// MARK: - W12 Reader card

private struct ReaderCardChapter: View {
    let v: WrappedVolume
    let act: WrappedActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    private var flipped: Bool { angle >= 90 }

    var body: some View {
        let a = v.w.archetype
        VStack(spacing: 0) {
            Text("Your reading type").storyKicker().frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 8).frame(maxHeight: 26)
            Button(action: flip) {
                TimelineView(.animation(paused: flipped || reduceMotion)) { tl in
                    // A slow bob while it waits face down.
                    let phase = flipped || reduceMotion ? 0 : sin(tl.date.timeIntervalSinceReferenceDate * 2 * .pi / 3.2)
                    ZStack {
                        ReaderCardBack(v: v).modifier(FlipFace(angle: angle, front: false))
                        ReaderCardFront(v: v).modifier(FlipFace(angle: angle, front: true))
                    }
                    .frame(width: 300, height: 430)
                    .offset(y: -3 - 3 * phase)
                    .rotationEffect(.degrees(1.2 * phase))
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(flipped ? "Reader card: \(a.name). \(a.definition)" : "Reader card, face down")
            .accessibilityHint(flipped ? "Turns the card back over" : "Turns the card over")
            Spacer(minLength: 10)
            ZStack {
                if flipped {
                    VStack(spacing: 10) {
                        Button("Share your card") { act.share(.readerCard) }
                            .buttonStyle(StoryButtonStyle(ground: v.ink.deepGround))
                        if !a.pairs.isEmpty {
                            Button("Find your \(a.pairs.hasPrefix("The ") ? String(a.pairs.dropFirst(4)) : a.pairs)", action: act.fuse)
                                .buttonStyle(StoryButtonStyle(ground: v.ink.deepGround, solid: false))
                        }
                    }
                    .transition(.opacity)
                } else {
                    Text("Tap the card to turn it over.").storyLine(18).opacity(0.8)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: 110, alignment: .bottom)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: flipped)
    }

    private func flip() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.85, bounce: 0.28)) {
            angle = flipped ? 0 : 180
        }
    }
}

/// The card's back: the month's bright, ruled in its deep like an index card.
private struct ReaderCardBack: View {
    let v: WrappedVolume

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Paperboxd")
                Spacer()
                Text([v.no, v.w.year].filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .storyKicker(1)
            Spacer()
            VStack(spacing: 14) {
                StoryMark(width: 96)
                Text("Reader card").storyDisplay(34)
            }
            Spacer()
            Text("Tap to turn over").storyKicker(1)
        }
        .padding(20)
        .frame(width: 300, height: 430)
        .background {
            Canvas { ctx, size in
                for y in stride(from: 25.0, to: size.height, by: 26) {
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(v.ink.deep.opacity(0.13)))
                }
            }
            .background(v.ink.bright)
        }
        .foregroundStyle(v.ink.deep)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// The card's face: stock in the month's deep, its traits stamped in the bright.
struct ReaderCardFront: View {
    let v: WrappedVolume

    var body: some View {
        let a = v.w.archetype
        let stock = v.ink.stockGround
        VStack(spacing: 0) {
            HStack {
                Text("Reader card")
                Spacer()
                Text(v.issue.map { String(format: "%02d/%@", $0, String(v.w.year.suffix(2))) } ?? v.w.year)
            }
            .font(.geistMono(11, .semibold))
            .tracking(1.54)
            .textCase(.uppercase)
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background(v.ink.bright)
            .foregroundStyle(v.ink.deep)
            VStack(alignment: .leading, spacing: 0) {
                Text(a.kicker).storyKicker()
                Text(a.name).storyDisplay(34).padding(.top, 6)
                Text(a.definition).font(.geist(14.5)).lineSpacing(3.5).padding(.top, 10)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                if !a.traits.isEmpty {
                    WrappedFlowRow(spacing: 6) {
                        ForEach(Array(a.traits.prefix(3).enumerated()), id: \.offset) { i, t in
                            Stamp(text: t, color: v.ink.deep, fill: v.ink.bright, angle: [-3, 2, -1.5][i])
                        }
                    }
                    .padding(.top, 14)
                }
                Spacer(minLength: 8)
                StoryRule(opacity: 0.18)
                HStack(alignment: .firstTextBaseline) {
                    Text(a.statLabel).storyKicker(1)
                    Spacer()
                    Text(a.statValue).font(.geist(30, .black)).tracking(-1.65)
                }
                .padding(.vertical, 6)
                StoryRule(opacity: 0.18)
                HStack(alignment: .firstTextBaseline) {
                    Text("Pairs well with").storyKicker(1)
                    Spacer()
                    Text(a.pairs).font(.geist(14, .bold)).lineLimit(1)
                }
                .padding(.top, 9)
                HStack {
                    Text(v.w.reader.handle).storyKicker()
                    Spacer()
                    StoryMark()
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 14)
        }
        .frame(width: 300, height: 430)
        .background(stock.bg)
        .foregroundStyle(stock.fg)
        .environment(\.colorScheme, .light)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Dare

private struct DareChapter: View {
    let v: WrappedVolume

    var body: some View {
        let w = v.w, d = w.dare
        // "1 book" → 1 + "book"; anything else is set as a display line.
        let parts = d.target.split(separator: " ", maxSplits: 1).map(String.init)
        let number = parts.first.flatMap { Int($0) }
        VStack(alignment: .leading, spacing: 0) {
            TickerBand(text: [d.tag, d.target].filter { !$0.isEmpty }.joined(separator: " · "), bg: v.ink.deep, fg: v.ink.bright)
                .padding(.horizontal, -24)
            Text("The dare").storyKicker().padding(.top, 24)
            if let number {
                FitCount(value: number, max: 230).padding(.top, 18)
                Text("\(parts.count > 1 ? parts[1] : "") in \(w.nextMonth).").storyBold(28).padding(.top, 18)
            } else {
                Text(d.target).storyDisplay(58).padding(.top, 18)
            }
            Spacer(minLength: 10)
            Text(d.title).storyDisplay(40)
            Text(d.body).storyLine(18).padding(.top, 12)
        }
    }
}

// MARK: - W13 Back cover

private struct BackCoverChapter: View {
    let v: WrappedVolume
    let act: WrappedActions

    @State private var style = 0

    var body: some View {
        VStack(spacing: 0) {
            Text("The back cover · your month on one card").storyKicker().frame(maxWidth: .infinity, alignment: .leading)
            BackCoverCard(v: v, style: style)
                .scaleEffect(0.66)
                .frame(width: 402 * 0.66, height: 715 * 0.66)
                .padding(.top, 14)
                .animation(.cwOut(), value: style)
                .accessibilityElement(children: .combine)
            HStack(spacing: 18) {
                swatch(0, color: v.ink.bright, name: "\(v.w.month), bright")
                swatch(1, color: StoryGround.paper.bg, name: "Stock")
                swatch(2, color: v.ink.deep, name: "\(v.w.month), deep")
            }
            .padding(.top, 16)
            Spacer(minLength: 10)
            Button("Share this card") { act.share(.backCover(style)) }
                .buttonStyle(StoryButtonStyle(ground: v.ink.deepGround))
        }
        .sensoryFeedback(.selection, trigger: style)
    }

    private func swatch(_ s: Int, color: Color, name: String) -> some View {
        Button { style = s } label: {
            Circle().fill(color)
                .overlay(Circle().strokeBorder(StoryGround.paper.bg.opacity(0.35), lineWidth: 1.5))
                .frame(width: 40, height: 40)
                .padding(6)
                .overlay { if style == s { Circle().strokeBorder(StoryGround.paper.bg, lineWidth: 2) } }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(style == s ? .isSelected : [])
    }
}

/// The month on one card, 402 × 715: drawn in the Back cover chapter and,
/// full size, into the share image.
struct BackCoverCard: View {
    let v: WrappedVolume
    /// 0 the month's bright, 1 stock, 2 its deep.
    let style: Int
    /// Square for the share image, which has no page behind it.
    var rounded = true

    static let size = CGSize(width: 402, height: 715)

    var body: some View {
        let w = v.w
        let g = [v.ink.brightGround, v.ink.stockGround, v.ink.deepGround][min(max(style, 0), 2)]
        let shape = RoundedRectangle(cornerRadius: rounded ? 22 : 0, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Paperboxd Monthly")
                Spacer()
                Text([v.no, w.year].filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .storyKicker(1)
            StoryRule(opacity: 0.3).padding(.top, 10)
            FitText(text: w.month, max: 112).padding(.top, 24)
            Text("by \(w.reader.name)").storyBold(22).padding(.top, 16)
            if !w.books.isEmpty {
                HStack(spacing: 10) {
                    ForEach(w.books.prefix(4)) { StoryCover(url: $0.cover, title: $0.title, author: $0.author, width: 78) }
                }
                .padding(.top, 22)
            }
            StoryRule(opacity: 0.3).padding(.top, 22)
            VStack(alignment: .leading, spacing: 0) {
                row(w.totals.pages.formatted(), "pages")
                row(w.totals.books.formatted(), StoryMath.plural(w.totals.books, "book"))
                if w.streak.days > 0 { row("\(w.streak.days)", "day streak") }
                if w.rank.readers > 1 { row("Top \(w.rank.percentile)%", "of readers") }
            }
            .padding(.vertical, 6)
            StoryRule(opacity: 0.3)
            VStack(alignment: .leading, spacing: 0) {
                if let shelf = w.genres.first { field("Shelf", shelf.name) }
                field("Type", w.archetype.name)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            HStack {
                Text(w.reader.handle)
                Spacer()
                Text("paperboxd.in")
            }
            .storyKicker(1)
        }
        .padding(30)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(g.bg, in: shape)
        .overlay { if style == 2 { shape.strokeBorder(StoryGround.paper.bg.opacity(0.28), lineWidth: 2) } }
        .foregroundStyle(g.fg)
        .environment(\.colorScheme, g.scheme)
        .clipShape(shape)
    }

    private func row(_ figure: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(figure).font(.geist(44, .black)).tracking(-2.2).lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 150, alignment: .leading)
            Text(label).font(.geist(17, .medium))
        }
        .frame(height: 52)
    }

    private func field(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(key).storyKicker(1).frame(width: 72, alignment: .leading)
            Text(value).font(.geist(16, .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - W14 Outro

private struct OutroChapter: View {
    let v: WrappedVolume
    let act: WrappedActions

    var body: some View {
        let w = v.w, g = v.ink.brightGround, card = v.ink.deepGround
        VStack(alignment: .leading, spacing: 0) {
            TickerBand(text: ticker, bg: g.fg, fg: g.bg).padding(.horizontal, -24)
            Spacer(minLength: 10)
            Text(headline).storyDisplay(58).storyEnter(.rise)
            Text(v.isOpen ? "Every page you log goes into this volume." : "Your \(w.nextMonth) volume is open. Every page you log goes in it.")
                .storyLine().padding(.top, 16).storyEnter(.rise, delay: 0.15)
            Spacer(minLength: 10)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Overprint(score: 0, diameter: 44, meet: false, gap: 22).frame(width: 66, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Who reads like you?").font(.geist(21, .bold)).tracking(-0.42)
                        Text("Put your shelf next to a friend's and see where your inks overlap.")
                            .font(.geist(14.5)).lineSpacing(3).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button("Fuse with a friend", action: act.fuse).buttonStyle(StoryButtonStyle(ground: card))
            }
            .padding(18)
            .background(card.bg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .foregroundStyle(card.fg)
            .environment(\.colorScheme, .dark)
            .storyEnter(.rise, delay: 0.3)
        }
    }

    private var headline: String {
        let w = v.w
        guard let left = v.daysLeft else { return "See you in \(w.nextMonth), \(w.reader.first)." }
        if left == 0 { return "Last day of \(w.month), \(w.reader.first)." }
        return "\(StoryMath.Spell(left)) \(StoryMath.plural(left, "day")) left in \(w.month), \(w.reader.first)."
    }

    private var ticker: String {
        v.isOpen ? "\(v.no) · \(v.w.month) · still being written" : "\(v.nextNo) · \(v.w.nextMonth) · starts now"
    }
}

// MARK: - Share images

/// A chapter or card as a 9:16 share image, with the running head and the reader's handle.
struct StoryShareFrame<Content: View>: View {
    let label: String
    let handle: String
    let ground: StoryGround
    @ViewBuilder let content: Content

    static var size: CGSize { CGSize(width: 402, height: 715) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                Spacer()
                Text(handle)
            }
            .storyKicker(1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 22)
                .padding(.bottom, 18)
            HStack {
                Text("paperboxd.in")
                Spacer()
                StoryMark()
            }
            .storyKicker(1)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 26)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(ground.bg)
        .foregroundStyle(ground.fg)
        .environment(\.colorScheme, ground.scheme)
        .environment(\.storyStill, true)
        .dynamicTypeSize(.large)
    }
}

// MARK: - Flow layout (also used by Explore and onboarding)

/// Wraps its children onto as many rows as they need.
struct WrappedFlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
