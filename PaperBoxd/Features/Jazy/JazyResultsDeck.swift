import SwiftUI

/// Beats 03 and 04 of Ask Jazy (boards AppJazyDeck, AppJazyMatch).
///
///   03 · The pull   one cover comes out of the wall between two spines; the
///                   score counts up in mono. Throw left slots it back, right
///                   pulls the next; either way the next cover deals in.
///   04 · The match  the screen exhales to surface: hairlines, whitespace,
///                   and Open book zooms the cover into the Book page.
struct JazyResultsDeck: View {
    let query: String
    /// Jazy's one-line framing of the deck ("Three quiet ones, since Stoner
    /// landed"). Shown on the first card only.
    var intro: String? = nil
    let matches: [VibeMatch]
    let user: User
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoom
    @State private var index = 0
    /// false = 03 (the pull), true = 04 (the match). One book, two beats.
    @State private var expanded = false
    /// The card being thrown. Kept after the throw so the old card stays
    /// gone while the next one deals in.
    @State private var leavingId: String?
    @State private var leavingDirection: CGFloat = -1
    @State private var drag: CGSize = .zero
    @State private var openMatch: VibeMatch?
    @State private var openCount = 0
    @State private var standing = false

    private static let flickDistance: CGFloat = 110

    private var done: Bool { index >= matches.count }
    private var current: VibeMatch? { done ? nil : matches[index] }
    private var pastThreshold: Bool { abs(drag.width) > Self.flickDistance }
    /// Reduced motion: no follow, no tilt, no throw — covers crossfade.
    private var motion: CGFloat { reduceMotion ? 0 : 1 }

    var body: some View {
        ZStack {
            (expanded ? Color.surface : Color.paper).ignoresSafeArea()

            if done {
                exhausted
                    .transition(.opacity)
            } else if let current {
                if expanded {
                    JazyMatchSheet(query: query, match: current, zoom: zoom,
                                   onBack: { withAnimation(.easeInOut(duration: 0.35)) { expanded = false } },
                                   onOpen: { openCount += 1; openMatch = current },
                                   onNext: {
                                       withAnimation(.easeInOut(duration: 0.35)) { expanded = false }
                                       advance()
                                   })
                        .transition(.opacity)
                } else {
                    pullBeat(current)
                        .transition(.opacity)
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pastThreshold) { _, crossed in crossed }
        .sensoryFeedback(.selection, trigger: index)
        .sensoryFeedback(.impact(weight: .light), trigger: openCount)
        .fullScreenCover(item: $openMatch) { match in
            NavigationStack {
                BookDetailView(bookId: match.book.id, user: user, jazyMatch: (match.matchPercent, query))
                    .navigationDestination(for: String.self) { bookId in
                        BookDetailView(bookId: bookId, user: user)
                    }
                    .navigationDestination(for: AuthorNav.self) { AuthorDetailView(nav: $0) }
            }
            // Covers sit above MainTabView's overlay; celebrations need their own.
            .overlay { CelebrationOverlayView() }
            // The match cover grows into the Book page (iOS 18 zoom).
            .navigationTransition(.zoom(sourceID: match.id, in: zoom))
        }
    }

    // MARK: - 03 · The pull

    private func pullBeat(_ match: VibeMatch) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("The pull").foregroundStyle(Color.ink)
                    Spacer()
                    Text("03 / hinge").foregroundStyle(Color.muted)
                }
                .cw(.label)
                Rectangle().fill(Color.line).frame(height: 1).padding(.top, 14)
                Text("“\(query)”")
                    .font(.geist(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                    .padding(.top, 11)
                if index == 0, let intro, !intro.isEmpty {
                    Text(intro)
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                        .lineLimit(2)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 16)

            VStack(spacing: 0) {
                pulled(match)
                    .padding(.top, 26)

                Group {
                    if reduceMotion {
                        Text("\(match.matchPercent)")
                    } else {
                        CountUpText(target: match.matchPercent, duration: 1.1,
                                    font: .geistMono(54, .medium, relativeTo: .largeTitle),
                                    color: Color.ink, grouping: false)
                    }
                }
                .font(.geistMono(54, .medium, relativeTo: .largeTitle))
                .tracking(-1.6)
                .monospacedDigit()
                .foregroundStyle(Color.ink)
                .id(match.id)   // re-runs the count-up for each pulled book
                .padding(.top, 28)
                .accessibilityLabel("\(match.matchPercent) match")

                Text("match").cw(.label).foregroundStyle(Color.muted)
                    .accessibilityHidden(true)

                Text(match.book.title)
                    .font(.geist(27, .semibold, relativeTo: .title))
                    .tracking(-0.8)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 26)
                    .padding(.top, 20)
                if !match.book.authorLine.isEmpty {
                    Text(match.book.authorLine)
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .padding(.top, 6)
                }
                if !match.book.categories.isEmpty {
                    Text(match.book.categories.prefix(3).joined(separator: " · "))
                        .cw(.label)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                        .padding(.horizontal, 26)
                        .padding(.top, 8)
                }
            }

            Spacer(minLength: 0)

            pullActions
        }
    }

    /// The cover out of the wall, between two spines that stay put — that is
    /// what makes the throw feel physical.
    private func pulled(_ match: VibeMatch) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            JazySpine(colour: 1)
                .frame(width: 22, height: 226)
                .rotationEffect(.degrees(-7), anchor: .bottomLeading)
                .opacity(0.8)

            ZStack {
                let thrown = leavingId == match.id
                BookCoverView(url: match.book.coverURL, width: 154, cornerRadius: CW.coverRadius,
                              title: match.book.title,
                              author: match.book.authorLine.isEmpty ? nil : match.book.authorLine,
                              lifted: true)
                    .offset(x: (thrown ? 520 * leavingDirection : drag.width) * motion,
                            y: drag.height * 0.12 * motion)
                    // Tilt follows the throw, so it pivots off the wrist.
                    .rotationEffect(.degrees((thrown ? 9 * leavingDirection : drag.width / 22) * motion))
                    .opacity(thrown ? 0 : 1)
                    .id(match.id)
                    .transition(.asymmetric(
                        insertion: reduceMotion ? .opacity : .modifier(active: DealIn(active: true), identity: DealIn(active: false)),
                        removal: .identity))
                    .gesture(swipe)
                    .accessibilityAction(named: "Slot back") { skip(direction: -1) }
                    .accessibilityAction(named: "Pull next") { skip(direction: 1) }
            }
            .frame(width: 154, height: 231)

            JazySpine(colour: 4)
                .frame(width: 28, height: 200)
                .opacity(0.8)
        }
        .frame(height: 238, alignment: .bottom)
    }

    private var pullActions: some View {
        VStack(spacing: 16) {
            HStack {
                Button("← slot back") { skip(direction: -1) }
                    .foregroundStyle(drag.width < -Self.flickDistance * 0.6 ? Color.ink : Color.muted)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(matches.indices, id: \.self) { i in
                        Capsule()
                            .fill(i == index ? Color.ink : Color.line2)
                            .frame(width: i == index ? 18 : 4, height: 4)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Book \(index + 1) of \(matches.count)")
                Spacer()
                Button("pull next →") { skip(direction: 1) }
                    .foregroundStyle(drag.width > Self.flickDistance * 0.6 ? Color.ink : Color.muted)
            }
            .buttonStyle(.plain)
            .cw(.label)
            .frame(minHeight: 44)
            .padding(.top, 4)
            .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
            .animation(.cwOut(), value: index)

            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { expanded = true }
                } label: {
                    HStack(spacing: 8) {
                        Text("Why it fits")
                        Image(systemName: "chevron.down")
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))

                Button(action: onClose) {
                    Image(systemName: "arrow.uturn.left")
                        .font(.system(size: 17))
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(CWButtonStyle(kind: .line, icon: true))
                .accessibilityLabel("Back to Ask Jazy")
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 8)
    }

    // MARK: - The end of the shelf

    private var exhausted: some View {
        VStack(spacing: 16) {
            // Every book thrown goes back on the shelf.
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<min(matches.count, Self.slots.count), id: \.self) { i in
                    JazySpine(colour: i)
                        .frame(width: Self.slots[i].w, height: Self.slots[i].h)
                        .offset(y: standing ? 0 : 24 * motion)
                        .opacity(standing ? 1 : 0)
                        .animation(reduceMotion ? .easeInOut(duration: CW.d2)
                                                : .cwOut(CW.d4).delay(Double(i) * 0.06), value: standing)
                }
            }
            .frame(height: 96, alignment: .bottom)
            .padding(.bottom, 8)

            Text("end of shelf").cw(.label).foregroundStyle(Color.muted)
            Text("That was all \(matches.count). Another shelf?")
                .font(.geist(24, .semibold, relativeTo: .title2))
                .tracking(-0.6)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
            Button("New label", action: onClose)
                .buttonStyle(CWButtonStyle(kind: .ink))
        }
        .padding(.horizontal, 40)
        .onAppear { standing = true }
    }

    private static let slots: [(w: CGFloat, h: CGFloat)] = [
        (18, 84), (24, 96), (16, 72), (22, 90), (20, 80), (26, 92), (14, 76), (20, 88),
    ]

    // MARK: - Throw

    private var swipe: some Gesture {
        DragGesture()
            .onChanged { value in
                guard leavingId != current?.id else { return }
                drag = value.translation
            }
            .onEnded { value in
                guard leavingId != current?.id else { return }
                if abs(value.translation.width) > Self.flickDistance {
                    skip(direction: value.translation.width < 0 ? -1 : 1)
                } else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { drag = .zero }
                }
            }
    }

    /// Throw this card the way it was swiped (350 ms ease-in to ±520 pt),
    /// then deal the next.
    private func skip(direction: CGFloat) {
        guard let current, leavingId != current.id else { return }
        leavingDirection = direction
        let d = reduceMotion ? CW.d2 : 0.35
        withAnimation(reduceMotion ? .easeInOut(duration: d) : .easeIn(duration: d)) {
            leavingId = current.id
            drag = .zero
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + d) { advance() }
    }

    /// The next cover deals in from the right with 6° of tilt, 560 ms.
    private func advance() {
        withAnimation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(CW.d4)) { index += 1 }
    }
}

private struct DealIn: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content
            .offset(x: active ? 90 : 0)
            .rotationEffect(.degrees(active ? 6 : 0))
            .opacity(active ? 0 : 1)
    }
}

// MARK: - 04 · The match

/// The calm resolution: white surface, hairlines, no boxes. The left side is
/// your ask, the right the book's own categories. Nothing pretends: an empty
/// reason shows the fallback line, an empty caveat is left out.
private struct JazyMatchSheet: View {
    let query: String
    let match: VibeMatch
    let zoom: Namespace.ID
    let onBack: () -> Void
    let onOpen: () -> Void
    let onNext: () -> Void

    private var book: Book { match.book }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("04 / the match").cw(.label).foregroundStyle(Color.muted)

                header.padding(.top, 18)

                askedVsIs.padding(.top, 26)

                section("Why it fits", match.matchReason.isEmpty
                        ? "Jazy matched this on the shelf's own signals."
                        : match.matchReason)
                    .padding(.top, 26)

                if !match.matchCaveat.isEmpty {
                    section("What it isn't", match.matchCaveat, muted: true)
                        .padding(.top, 26)
                }

                Text("Pulled from your vibe · not a bestseller list")
                    .cw(.label)
                    .foregroundStyle(Color.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 14)
                    .overlay(alignment: .top) { hairline }
                    .padding(.top, 26)
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .overlay(alignment: .topTrailing) {
            Button(action: onBack) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
            .accessibilityLabel("Back to the pull")
        }
    }

    private var hairline: some View {
        Rectangle().fill(Color.line).frame(height: 1)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            BookCoverView(url: book.coverURL, width: 64, cornerRadius: CW.coverRadius,
                          title: book.title, author: book.authorLine.isEmpty ? nil : book.authorLine)
                .matchedTransitionSource(id: match.id, in: zoom)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.geist(21, .semibold, relativeTo: .title2))
                    .tracking(-0.4)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !book.authorLine.isEmpty {
                    Text(book.authorLine)
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(match.matchPercent)")
                    .font(.geistMono(34, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
                Text("match").cw(.label).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var askedVsIs: some View {
        HStack(spacing: 0) {
            column("You asked", query)
            Rectangle().fill(Color.line).frame(width: 1)
            column("What it is", book.categories.isEmpty ? "—" : book.categories.prefix(3).joined(separator: ", ").lowercased())
                .padding(.leading, 20)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { hairline }
        .overlay(alignment: .bottom) { hairline }
    }

    private func column(_ eyebrow: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow).cw(.label).foregroundStyle(Color.muted)
            Text(text)
                .font(.geist(15, relativeTo: .subheadline))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 18)
        .accessibilityElement(children: .combine)
    }

    private func section(_ eyebrow: String, _ body: String, muted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow).cw(.label).foregroundStyle(Color.muted)
            Text(body)
                .font(.geist(17, relativeTo: .body))
                .tracking(-0.1)
                .lineSpacing(5)
                .foregroundStyle(muted ? Color.ink2 : Color.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    Text("Open book")
                    Image(systemName: "arrow.right")
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))

            Button(action: onNext) {
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: 17))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(CWButtonStyle(kind: .line, icon: true))
            .accessibilityLabel("Pull the next book")
        }
        .padding(.horizontal, 26)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Color.surface)
        .overlay(alignment: .top) { hairline }
    }
}
