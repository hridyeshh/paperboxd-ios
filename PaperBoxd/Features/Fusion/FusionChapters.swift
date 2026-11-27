import SwiftUI

// A Fusion as a two-ink print ("Editions", boards F2–F6): you print in yellow,
// they print in blue, and the inks overprint to green where your shelves meet.
// Pages the two shelves can't fill honestly are skipped, not shown empty.

struct FusionActions {
    var toast: (String) -> Void = { _ in }
    var share: () -> Void = {}
    var explore: () -> Void = {}
    var next: () -> Void = {}
    var addToTBR: ([FusionBook]) -> Void = { _ in }
    /// Opens the chat with them, a first line already drafted.
    var chat: (String) -> Void = { _ in }
    /// Create a Fusion with someone else.
    var fuseAnother: () -> Void = {}
}

struct FusionChapter: Identifiable {
    let id: String
    let ground: StoryGround
    var holds = false
    var shareable = true
    let content: (FusionStory, FusionActions) -> AnyView

    static func all(for s: FusionStory) -> [FusionChapter] {
        var c: [FusionChapter] = [
            .init(id: "score", ground: .paper) { s, _ in AnyView(ScorePage(s: s)) },
            .init(id: "common", ground: .ink) { s, _ in AnyView(CommonPage(s: s)) },
        ]
        if QuizPage.book(s) != nil {
            c.append(.init(id: "quiz", ground: .paper, holds: true, shareable: false) { s, _ in AnyView(QuizPage(s: s)) })
        }
        if !s.sharedLoved.isEmpty { c.append(.init(id: "loved", ground: .ink) { s, _ in AnyView(LovedPage(s: s)) }) }
        if !s.agree.isEmpty { c.append(.init(id: "agree", ground: .paper) { s, _ in AnyView(AgreePage(s: s)) }) }
        if RedFlagPage.hasContent(s) {
            c.append(.init(id: "red-flag", ground: .ink, shareable: false) { AnyView(RedFlagPage(s: $0, act: $1)) })
        }
        if !s.forYou.isEmpty { c.append(.init(id: "their-shelf", ground: .paper) { AnyView(TheirShelfPage(s: $0, act: $1)) }) }
        if !s.forThem.isEmpty { c.append(.init(id: "your-shelf", ground: .ink) { s, _ in AnyView(YourShelfPage(s: s)) }) }
        if s.pick != nil { c.append(.init(id: "pick", ground: .paper) { s, _ in AnyView(PickPage(s: s)) }) }
        if s.wildcard != nil { c.append(.init(id: "wildcard", ground: .ink) { AnyView(WildcardPage(s: $0, act: $1)) }) }
        c.append(.init(id: "verdict", ground: .paper, shareable: false) { AnyView(VerdictPage(s: $0, act: $1)) })
        return c
    }
}

/// "● You  ● Alex  ● Together": a dot of each ink, and of what they make.
private func inkLegend(_ them: String) -> some View {
    HStack(spacing: 16) {
        ForEach(Array([(StoryInk.you.bright, "You"), (StoryInk.them.bright, them), (StoryInk.together, "Together")].enumerated()),
                id: \.offset) { _, item in
            HStack(spacing: 6) {
                Circle().fill(item.0).frame(width: 10, height: 10)
                Text(item.1).storyKicker(1).fontWeight(.semibold).lineLimit(1)
            }
        }
    }
    .accessibilityHidden(true)
}

private func stars(_ n: Int) -> String {
    let n = min(max(n, 0), 5)
    return String(repeating: "★", count: n) + String(repeating: "☆", count: 5 - n)
}

/// "A, B and C".
private func list(_ items: [String]) -> String {
    guard let last = items.last else { return "" }
    return items.count == 1 ? last : items.dropLast().joined(separator: ", ") + " and " + last
}

/// Up to three covers in a row, dealt in.
private struct CoverRow<Foot: View>: View {
    let books: [FusionBook]
    @ViewBuilder var foot: (Int) -> Foot

    var body: some View {
        let shown = Array(books.prefix(3))
        let width: CGFloat = shown.count == 1 ? 150 : shown.count == 2 ? 124 : 100
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, b in
                VStack(spacing: 12) {
                    StoryCover(url: b.coverURL, title: b.title, author: b.author, width: width, deep: true)
                        .rotationEffect(.degrees(shown.count == 1 ? -2 : [-3, 1.5, -1.5][i]))
                    foot(i)
                }
                .storyEnter(.deal, delay: 0.15 + Double(i) * 0.08)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

extension CoverRow where Foot == EmptyView {
    init(books: [FusionBook]) { self.init(books: books, foot: { _ in EmptyView() }) }
}

// MARK: - F2 Score

private struct ScorePage: View {
    let s: FusionStory

    var body: some View {
        VStack(spacing: 0) {
            Text("Taste Fusion").storyKicker().frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 10)
            Overprint(score: s.score, diameter: 210, me: s.me, them: s.them, ring: StoryGround.paper.bg)
            inkLegend(s.them.first).padding(.top, 14)
            FitCount(value: s.score, suffix: "%", max: 172, alignment: .center, duration: 1.2, delay: 0.6)
                .padding(.top, 34)
            Spacer(minLength: 10)
            Text(StoryMath.brand(s.scoreLine)).storyLine().multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }
}

// MARK: - F3 Common ground

private struct CommonPage: View {
    let s: FusionStory

    var body: some View {
        let on = Int((Double(s.agreement) / 100 * 12).rounded())
        VStack(alignment: .leading, spacing: 0) {
            Text("Common ground").storyKicker()
            FitCount(value: s.sharedCount, max: 250).padding(.top, 30)
            Text("\(StoryMath.plural(s.sharedCount, "book")) on both shelves.").storyBold(30).padding(.top, 22)
            Text(agreed).storyLine().padding(.top, 8)
            if s.sharedCount > 0 {
                HStack(spacing: 4) {
                    ForEach(0..<12, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(i < on ? AnyShapeStyle(StoryInk.you.bright) : AnyShapeStyle(.foreground.opacity(0.16)))
                            .frame(height: 30)
                            .storyEnter(.growY, delay: 0.3 + Double(i) * 0.04)
                    }
                }
                .padding(.top, 22)
                .accessibilityHidden(true)
                HStack {
                    Text("Agreed").storyKicker()
                    Spacer()
                    Text("\(s.agreement)%").storyKicker(1)
                }
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 10)
            if !s.sharedAuthors.isEmpty {
                Text("Authors you share").storyKicker()
                WrappedFlowRow(spacing: 8) {
                    ForEach(s.sharedAuthors.prefix(4), id: \.self) { Stamp(text: $0, size: 12) }
                }
                .padding(.top, 10)
            }
            if !s.sharedGenres.isEmpty {
                Text("Shelves you share").storyKicker().padding(.top, s.sharedAuthors.isEmpty ? 0 : 18)
                WrappedFlowRow(spacing: 8) {
                    ForEach(Array(s.sharedGenres.prefix(4).enumerated()), id: \.offset) { i, g in
                        let ink = i % 2 == 0 ? StoryInk.you : StoryInk.them
                        Stamp(text: g, color: ink.deep, fill: ink.bright, border: ink.bright, size: 12)
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    private var agreed: String {
        guard s.sharedCount > 0 else { return "Not one yet. Which makes the rest more interesting." }
        let n = Int((Double(s.sharedCount) * Double(s.agreement) / 100).rounded())
        if s.sharedCount == 1 { return n == 1 ? "And you agreed about it." : "And you didn't agree about it." }
        if n >= s.sharedCount { return "You agreed about every one of them." }
        if n == 0 { return "You agreed about none of them." }
        return "You agreed about \(StoryMath.spell(n)) of them."
    }
}

// MARK: - F4 Who rated it higher?

private struct QuizPage: View {
    let s: FusionStory

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// true: they guessed you.
    @State private var picked: Bool?

    /// A book you both rated, and not the same.
    static func book(_ s: FusionStory) -> FusionBook? {
        s.sharedLoved.first { $0.you != nil && $0.them != nil && $0.you != $0.them }
    }

    var body: some View {
        if let b = Self.book(s), let y = b.you, let t = b.them {
            let meWon = y > t
            VStack(alignment: .leading, spacing: 0) {
                Text("Quick one").storyKicker()
                Text("Who rated \(b.title) higher?").storyDisplay(38).padding(.top, 16)
                Spacer(minLength: 10)
                StoryCover(url: b.coverURL, title: b.title, author: b.author, width: 136, deep: true)
                    .rotationEffect(.degrees(-2))
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 10)
                HStack(spacing: 12) {
                    face(me: true, won: meWon, rating: y)
                    face(me: false, won: !meWon, rating: t)
                }
                ZStack(alignment: .topLeading) {
                    if let picked {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(winner(meWon: meWon, by: abs(y - t))).storyDisplay(30)
                            Text(verdict(right: picked == meWon, meWon: meWon, y: y, t: t)).storyLine(17)
                        }
                        .transition(.opacity.combined(with: .offset(y: 8)))
                    } else {
                        Text("Tap a face. The story waits for you.").storyLine(17).opacity(0.75)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                .padding(.top, 18)
            }
            .sensoryFeedback(trigger: picked) { _, new in new.map { $0 == meWon ? .success : .error } }
        }
    }

    private func face(me: Bool, won: Bool, rating: Int) -> some View {
        let done = picked != nil
        let ink = me ? StoryInk.you : StoryInk.them
        let person = me ? s.me : s.them
        return Button {
            guard picked == nil else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.4)) { picked = me }
        } label: {
            VStack(spacing: 10) {
                InkFace(person: person, tint: me ? StoryInk.youTint : StoryInk.themTint, size: 58)
                    .overlay(Circle().strokeBorder(ink.bright, lineWidth: 3))
                Text(me ? "You" : person.first).font(.geist(17, .bold)).tracking(-0.17).lineLimit(1)
                Text(done ? stars(rating) : " ").font(.geistMono(15, .semibold)).tracking(1.2).frame(minHeight: 16)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
            .background(done && won ? ink.bright : Color(rgb: 0xEBE5DB), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .foregroundStyle(done && won ? ink.deep : StoryGround.paper.fg)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .offset(y: done && won ? -6 : 0)
        .opacity(done && !won ? 0.55 : 1)
        .accessibilityLabel(me ? "You" : person.first)
        .accessibilityValue(done ? "\(rating) stars" : "")
    }

    private func winner(meWon: Bool, by diff: Int) -> String {
        "\(meWon ? "You" : s.them.first), by \(diff == 1 ? "one star" : "\(StoryMath.spell(diff)) stars")."
    }

    private func verdict(right: Bool, meWon: Bool, y: Int, t: Int) -> String {
        let them = s.them.first, yw = StoryMath.spell(y), tw = StoryMath.spell(t)
        switch (right, meWon) {
        case (true, false): return "You called it. \(StoryMath.Spell(t)) stars to your \(yw)."
        case (true, true): return "You called it. Your \(yw) to \(them)'s \(tw)."
        case (false, false): return "Not quite. \(them) gave it \(tw), you gave it \(yw)."
        case (false, true): return "Not quite. You gave it \(yw), \(them) gave it \(tw)."
        }
    }
}

// MARK: - Both loved

private struct LovedPage: View {
    let s: FusionStory

    var body: some View {
        let shown = Array(s.sharedLoved.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text("Both loved").storyKicker()
            Text(headline).storyDisplay(40).padding(.top, 16)
            Spacer(minLength: 10)
            CoverRow(books: shown) { i in
                Stamp(text: "✓ Both", angle: [-5, 3, -2][i], size: 11)
            }
            Spacer(minLength: 10)
            Text(list(shown.map(\.title)) + ".").storyLine(18)
        }
    }

    private var headline: String {
        if let top = s.sharedLoved.first, top.you == 5, top.them == 5 {
            return "You both gave \(top.title) five stars."
        }
        let n = max(s.lovedCount, s.sharedLoved.count)
        return "\(StoryMath.Spell(n)) \(StoryMath.plural(n, "book")) you both loved."
    }
}

// MARK: - Same shape of book

private struct AgreePage: View {
    let s: FusionStory

    var body: some View {
        let isAxes = s.agree.first?.kind == "axis"
        VStack(alignment: .leading, spacing: 0) {
            Text(isAxes ? "Same shape of book" : "Same shelves").storyKicker()
            Text(isAxes ? "You want the same kind of book." : "You keep the same shelves.").storyDisplay(40).padding(.top, 16)
            Spacer(minLength: 10)
            VStack(alignment: .leading, spacing: 22) {
                ForEach(Array(s.agree.prefix(4).enumerated()), id: \.offset) { i, a in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(a.phrase).font(.geist(17, .semibold, relativeTo: .headline)).tracking(-0.17)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text("\(a.you) · \(a.them)").font(.geistMono(13, .semibold)).monospacedDigit()
                        }
                        // The two inks overprint where you agree.
                        ZStack(alignment: .leading) {
                            Capsule().fill(.foreground.opacity(0.1))
                            bar(a.you, StoryInk.you.bright)
                            bar(a.them, StoryInk.them.bright).blendMode(.multiply)
                        }
                        .compositingGroup()
                        .frame(height: 14)
                        .storyEnter(.growX, delay: 0.2 + Double(i) * 0.12)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(a.phrase): you \(a.you), \(s.them.first) \(a.them)")
                }
            }
            Spacer(minLength: 10)
            inkLegend(s.them.first)
            if isAxes {
                Text("\(StoryMath.Spell(s.agree.count)) of nine taste axes · both confident").storyKicker().padding(.top, 10)
            }
        }
    }

    private func bar(_ value: Int, _ color: Color) -> some View {
        Capsule().fill(color).scaleEffect(x: CGFloat(min(max(value, 2), 100)) / 100, anchor: .leading)
    }
}

// MARK: - F5 Red flag

private struct RedFlagPage: View {
    let s: FusionStory
    let act: FusionActions

    static func hasContent(_ s: FusionStory) -> Bool {
        (s.disagreement?.you != nil && s.disagreement?.them != nil) || !s.splits.isEmpty
    }

    var body: some View {
        if let d = s.disagreement, let y = d.you, let t = d.them {
            VStack(alignment: .leading, spacing: 0) {
                Text("Red flag · your biggest split").storyKicker()
                Spacer(minLength: 10)
                StoryCover(url: d.coverURL, title: d.title, author: d.author, width: 150, deep: true)
                    .rotationEffect(.degrees(2))
                    .frame(maxWidth: .infinity)
                    .storyEnter(.rise)
                HStack(alignment: .bottom, spacing: 10) {
                    side("You", y, StoryInk.you.bright, .leading, delay: 0.2)
                    Text("vs").storyDisplay(26).opacity(0.6).padding(.bottom, 40)
                    side(s.them.first, t, StoryInk.them.bright, .trailing, delay: 0.35)
                }
                .padding(.top, 30)
                Spacer(minLength: 10)
                Text("We need to talk about \(d.title).").storyDisplay(34)
                settle("We need to talk about \(d.title). You gave it \(StoryMath.spell(t)) \(StoryMath.plural(t, "star"))?")
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text("Red flag · where you split").storyKicker()
                Text("Not the same reader.").storyDisplay(40).padding(.top, 16)
                Spacer(minLength: 10)
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(s.splits.prefix(3).enumerated()), id: \.offset) { _, sp in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(sp.label).storyKicker()
                            Text(sp.you).font(.geist(19, .bold)).foregroundStyle(StoryInk.you.bright)
                            Text(sp.them).font(.geist(19, .bold)).foregroundStyle(StoryInk.them.bright)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .storyEnter(.rise)
                Spacer(minLength: 10)
                if let sp = s.splits.first { settle("We need to talk. \(sp.them)? Really?") }
            }
        }
    }

    private func side(_ name: String, _ rating: Int, _ color: Color, _ align: HorizontalAlignment, delay: Double) -> some View {
        VStack(alignment: align, spacing: 0) {
            Text(name).storyKicker(1).lineLimit(1)
            FitText(text: "\(rating)", max: 132, alignment: align).padding(.top, 10).storyEnter(.rise, delay: delay)
            Text(stars(rating)).font(.geistMono(14, .semibold)).tracking(1.4).padding(.top, 12)
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: align, vertical: .center))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(rating) stars")
    }

    private func settle(_ draft: String) -> some View {
        Button { act.chat(draft) } label: {
            Label("Settle this in chat", systemImage: "bubble.left")
        }
        .buttonStyle(StoryButtonStyle(ground: .ink))
        .padding(.top, 20)
    }
}

// MARK: - From their shelf

private struct TheirShelfPage: View {
    let s: FusionStory
    let act: FusionActions

    var body: some View {
        let shown = Array(s.forYou.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text("From \(s.them.first)'s shelf").storyKicker()
            Text(shown.count == 1 ? "\(s.them.first) loves this one. You haven't read it." : "\(s.them.first) loves these. You haven't read them.")
                .storyDisplay(40).padding(.top, 16)
            Spacer(minLength: 10)
            CoverRow(books: shown) { i in
                // One book: the button below already says it.
                if shown.count > 1 {
                    Button { act.addToTBR([shown[i]]) } label: {
                        Text("+ TBR").storyKicker(1).frame(minWidth: 60, minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(shown[i].title) to your TBR")
                }
            }
            Spacer(minLength: 10)
            if shown.count == 1, let b = shown.first {
                Text(b.title).storyTitle(22)
                if let reason = b.reason { Text(StoryMath.brand(reason)).storyKicker().padding(.top, 6) }
            }
            Button(s.forYou.count == 1 ? "Add to your TBR" : "Add all \(s.forYou.count) to your TBR") { act.addToTBR(s.forYou) }
                .buttonStyle(StoryButtonStyle(ground: .paper))
                .padding(.top, 16)
        }
    }
}

// MARK: - From your shelf

private struct YourShelfPage: View {
    let s: FusionStory

    var body: some View {
        let shown = Array(s.forThem.prefix(3))
        VStack(alignment: .leading, spacing: 0) {
            Text("From your shelf").storyKicker()
            Text(shown.count == 1 ? "Give \(s.them.first) this one." : "Give \(s.them.first) these.").storyDisplay(40).padding(.top, 16)
            Spacer(minLength: 10)
            CoverRow(books: shown)
            Spacer(minLength: 10)
            if shown.count == 1, let b = shown.first { Text(b.title).storyTitle(22).padding(.bottom, 8) }
            Text("\(s.them.first) sees \(shown.count == 1 ? "it" : "these") in their Fusion too.").storyLine(18)
        }
    }
}

// MARK: - The pick

private struct PickPage: View {
    let s: FusionStory

    var body: some View {
        if let p = s.pick {
            VStack(alignment: .leading, spacing: 0) {
                Text("The pick · for both of you").storyKicker()
                Spacer(minLength: 10)
                StoryCover(url: p.book.coverURL, title: p.book.title, author: p.book.author, width: 170, deep: true)
                    .rotationEffect(.degrees(-2))
                    .frame(maxWidth: .infinity)
                    .storyEnter(.rise)
                Spacer(minLength: 10)
                Text(p.book.title).storyDisplay(40)
                if !p.book.author.isEmpty { Text(p.book.author).storyKicker().padding(.top, 8) }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(p.reasons.prefix(3).enumerated()), id: \.offset) { _, r in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            who(r.who)
                            Text(StoryMath.brand(r.text)).storyLine(17)
                        }
                    }
                }
                .padding(.top, 16)
                if s.waitingCount > 1 {
                    Text("One of \(s.waitingCount) books waiting for both of you").storyKicker().padding(.top, 14)
                }
            }
        }
    }

    /// Whose reason: your ink, theirs, or both overprinted.
    @ViewBuilder private func who(_ w: String) -> some View {
        switch w {
        case "you": Circle().fill(StoryInk.you.bright).frame(width: 10, height: 10)
        case "them": Circle().fill(StoryInk.them.bright).frame(width: 10, height: 10)
        default: Overprint(score: 0, diameter: 10, meet: false, gap: 6).frame(width: 16, height: 10)
        }
    }
}

// MARK: - Wildcard

private struct WildcardPage: View {
    let s: FusionStory
    let act: FusionActions

    var body: some View {
        if let w = s.wildcard {
            VStack(alignment: .leading, spacing: 0) {
                Text("One wildcard").storyKicker()
                Spacer(minLength: 10)
                StoryCover(url: w.book.coverURL, title: w.book.title, author: w.book.author, width: 170, deep: true)
                    .rotationEffect(.degrees(3))
                    .frame(maxWidth: .infinity)
                    .storyEnter(.rise)
                Spacer(minLength: 10)
                Text(w.book.title).storyDisplay(40)
                Text(StoryMath.brand(w.reasons.first?.text ?? "Neither of you usually reads this.")).storyLine(18).padding(.top, 10)
                HStack(spacing: 10) {
                    Button("Take the risk") { act.addToTBR([w.book]) }
                        .buttonStyle(StoryButtonStyle(ground: .ink))
                    Button("Not this time", action: act.next)
                        .buttonStyle(StoryButtonStyle(ground: .ink, solid: false))
                }
                .padding(.top, 20)
            }
        }
    }
}

// MARK: - F6 Verdict

private struct VerdictPage: View {
    let s: FusionStory
    let act: FusionActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamped = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The verdict").storyKicker()
            Text("\(StoryMath.duoName(s.score)).").storyDisplay(92, leading: 0.88).padding(.top, 22)
            HStack {
                Overprint(score: s.score, diameter: 120, me: s.me, them: s.them, meet: false, face: 34, ring: StoryGround.paper.bg)
                Spacer()
                Text("\(s.score)%")
                    .font(.geist(30, .black)).tracking(-0.9)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.foreground, lineWidth: 3))
                    .rotationEffect(.degrees(-4))
                    .scaleEffect(stamped || reduceMotion ? 1 : 1.35)
                    .opacity(stamped || reduceMotion ? 1 : 0)
            }
            .padding(.top, 22)
            Text(StoryMath.brand(s.verdict)).storyLine().padding(.top, 22)
            if !s.verdictSub.isEmpty {
                Text(StoryMath.brand(s.verdictSub)).storyLine(16).opacity(0.72).padding(.top, 6)
            }
            Text("Bookends 80+ · Shelf mates 60–79 · Friendly rivals 40–59 · Opposite shelves").storyKicker().padding(.top, 14)
            Spacer(minLength: 10)
            VStack(spacing: 10) {
                Button("Share our card", action: act.share).buttonStyle(StoryButtonStyle(ground: .paper))
                Button("Explore your Fusion", action: act.explore).buttonStyle(StoryButtonStyle(ground: .paper, solid: false))
                Button("Fuse with someone else", action: act.fuseAnother)
                    .font(.geist(15, .semibold))
                    .buttonStyle(.plain)
                    .frame(minHeight: 34)
            }
        }
        .onAppear {
            withAnimation(.spring(duration: 0.55, bounce: 0.45).delay(0.25)) { stamped = true }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: stamped)
    }
}
