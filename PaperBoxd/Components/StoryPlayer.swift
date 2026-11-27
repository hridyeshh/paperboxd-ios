import Combine
import SwiftUI

// The one story player Wrapped and Fusion share: thin segments, a mono label
// and close, tap zones, sideways swipes, hold to pause, swipe down to close,
// 5 s a chapter. Chapters turn like pages ("Editions"); each draws its own
// ground so the turn shows what is underneath. The foot is a folio, the share
// pill and the mark. Shared pieces (inks, figures, book objects) are StoryKit.

// MARK: - Grounds

/// A chapter's ground and the colour printed on it. Fixed, not themed: the
/// story looks the same in light and dark. A Wrapped month prints on its own
/// inks (`StoryInk`); these two are the neutral pair Fusion and the chrome use.
struct StoryGround: Hashable {
    let bg: Color
    let fg: Color
    let dark: Bool

    /// Warm stock under the plain ink.
    static let paper = StoryGround(bg: Color(rgb: 0xF5F0E8), fg: Color(rgb: 0x1A1A19), dark: false)
    static let ink = StoryGround(bg: Color(rgb: 0x1A1A19), fg: Color(rgb: 0xF5F0E8), dark: true)

    /// Glass, avatars and covers inside a chapter follow this.
    var scheme: ColorScheme { dark ? .dark : .light }
}

extension EnvironmentValues {
    /// True while `ImageRenderer` draws a share card: every move shows its end state.
    @Entry var storyStill = false
    /// Covers fetched ahead, keyed by URL (AsyncImage never loads in a renderer).
    @Entry var storyCovers: [String: UIImage] = [:]
}

/// What a chapter can ask the player for.
struct StoryNav {
    var next: () -> Void = {}
    var share: () -> Void = {}
}

// MARK: - Player

struct StoryPlayer<Page: View>: View {
    let count: Int
    /// Mono label in the head ("Paperboxd Monthly · No. 08").
    let label: String
    /// "Wrapped" / "Fusion", for the close label.
    let name: String
    /// A sheet over the story holds it.
    var isPaused = false
    /// "Share this page" (Wrapped) or "Share our card" (Fusion).
    var shareTitle = "Share this page"
    let ground: (Int) -> StoryGround
    /// Games wait for a tap instead of moving on by themselves.
    var holds: (Int) -> Bool = { _ in false }
    /// Chapters that draw their own actions hide the share pill.
    var shareable: (Int) -> Bool = { _ in true }
    let onShare: (Int) -> Void
    let onClose: () -> Void
    let page: (Int, StoryNav) -> Page

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var index: Int
    @State private var forward = true
    @State private var progress: Double = 0
    @State private var held = false
    @State private var holdTask: Task<Void, Never>?
    @State private var drop: CGFloat = 0
    @State private var width: CGFloat = 393

    private static var duration: Double { 5 }
    private static var tick: Double { 0.05 }
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    init(count: Int, label: String, name: String, start: Int = 0, isPaused: Bool = false,
         shareTitle: String = "Share this page",
         ground: @escaping (Int) -> StoryGround,
         holds: @escaping (Int) -> Bool = { _ in false },
         shareable: @escaping (Int) -> Bool = { _ in true },
         onShare: @escaping (Int) -> Void, onClose: @escaping () -> Void,
         @ViewBuilder page: @escaping (Int, StoryNav) -> Page) {
        self.count = count
        self.label = label
        self.name = name
        self.isPaused = isPaused
        self.shareTitle = shareTitle
        self.ground = ground
        self.holds = holds
        self.shareable = shareable
        self.onShare = onShare
        self.onClose = onClose
        self.page = page
        _index = State(initialValue: min(max(0, start), max(0, count - 1)))
    }

    /// Reduced motion and VoiceOver turn auto-advance off; taps still move.
    private var autoAdvance: Bool { !reduceMotion && !voiceOver }

    var body: some View {
        let g = ground(index)
        ZStack {
            pageView(index)
                .id(index)
                // The lower page number lies on top: it turns away going forward, back in going back.
                .zIndex(-Double(index))
                .transition(turn)
        }
        .overlay(alignment: .top) { head(g) }
        .overlay(alignment: .bottom) { foot(g) }
        .overlay { if held { pausePill.transition(.opacity) } }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    beginHold()
                    let t = v.translation
                    if t.height > 0, t.height > abs(t.width) { drop = t.height }
                }
                .onEnded(endTouch)
        )
        .offset(y: drop * 0.6)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onReceive(timer) { _ in advance() }
        .animation(.cwOut(CW.d2), value: held)
        .sensoryFeedback(.selection, trigger: index)
        // ponytail: chapters are fixed posters, so type stops growing at xxxLarge; VoiceOver reads every line.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .statusBarHidden()
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next chapter") { go(1, tapped: true) }
        .accessibilityAction(named: "Previous chapter") { go(-1, tapped: true) }
        .accessibilityAction(named: held ? "Resume" : "Pause") { held.toggle() }
        .accessibilityAction(named: "Close \(name)") { onClose() }
    }

    private var turn: AnyTransition {
        if reduceMotion { return .opacity }
        return forward
            ? .asymmetric(insertion: .pageUnderneath, removal: .pageTurnAway)
            : .asymmetric(insertion: .pageTurnAway, removal: .pageUnderneath)
    }

    /// One opaque page: its ground edge to edge, the chapter inside the margins.
    private func pageView(_ i: Int) -> some View {
        let g = ground(i)
        return page(i, StoryNav(next: { go(1, tapped: true) }, share: { onShare(i) }))
            // min 0: a page that runs long overflows its margin instead of pushing the chrome.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.top, 62)
            .padding(.bottom, 66)
            .background(g.bg.ignoresSafeArea())
            .foregroundStyle(g.fg)
            .tint(g.fg)
            .environment(\.colorScheme, g.scheme)
    }

    // MARK: Chrome

    private func head(_ g: StoryGround) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(g.fg.opacity(0.24))
                        .overlay(alignment: .leading) {
                            GeometryReader { bar in
                                Capsule().fill(g.fg).frame(width: bar.size.width * fill(i))
                            }
                        }
                        .clipShape(Capsule())
                        .frame(height: 2.5)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .accessibilityHidden(true)

            StoryHead(label: label, name: name, onClose: onClose)
                .padding(.top, 5)
        }
        .foregroundStyle(g.fg)
        .environment(\.colorScheme, g.scheme)
    }

    /// Folio left, the share pill in the middle, the mark right.
    private func foot(_ g: StoryGround) -> some View {
        ZStack {
            HStack {
                Text(String(format: "%02d", index + 1))
                    .font(.geistMono(11, .semibold))
                    .tracking(1.2)
                    .accessibilityHidden(true)
                Spacer()
                StoryMark()
            }
            .opacity(0.6)
            if shareable(index) {
                StorySharePill(title: shareTitle, ground: g) { onShare(index) }
                    .transition(.opacity)
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 24)
        .padding(.bottom, 6)
        .foregroundStyle(g.fg)
        .animation(.cwOut(CW.d2), value: index)
    }

    private var pausePill: some View {
        HStack(spacing: 8) {
            Image(systemName: "pause.fill").font(.system(size: 13, weight: .semibold))
            Text("Held · paused").font(.geist(14, .semibold))
        }
        .foregroundStyle(StoryGround.ink.fg)
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(StoryGround.ink.bg.opacity(0.72), in: Capsule())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fill(_ i: Int) -> Double {
        if i < index { return 1 }
        if i > index { return 0 }
        return autoAdvance && !holds(index) ? progress : 1
    }

    // MARK: Playback

    private func advance() {
        guard autoAdvance, !held, !isPaused, !holds(index), progress < 1 else { return }
        progress = min(1, progress + Self.tick / Self.duration)
        // The last chapter holds instead of closing on its own.
        if progress >= 1, index < count - 1 { go(1, tapped: false) }
    }

    private func go(_ step: Int, tapped: Bool) {
        let next = index + step
        if next < 0 { progress = 0; return }
        if next >= count {
            if tapped { onClose() }
            return
        }
        // The direction has to land before the index, so the leaving page takes the right transition.
        forward = step > 0
        progress = 0
        DispatchQueue.main.async {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.45, 0.05, 0.25, 1, duration: 0.55)) {
                index = next
            }
        }
    }

    private func beginHold() {
        guard holdTask == nil else { return }
        holdTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.22))
            guard !Task.isCancelled else { return }
            held = true
        }
    }

    private func endTouch(_ v: DragGesture.Value) {
        holdTask?.cancel()
        holdTask = nil
        let t = v.translation
        if drop > 110 || (t.height > 110 && t.height > abs(t.width)) {
            onClose()
            return
        }
        withAnimation(.cwOut()) { drop = 0 }
        // A sideways swipe turns the page, like a book.
        if abs(t.width) > 50, abs(t.width) > abs(t.height) {
            held = false
            go(t.width < 0 ? 1 : -1, tapped: true)
            return
        }
        if held { held = false; return }
        // A stray drag isn't a tap.
        guard abs(t.width) < 14, abs(t.height) < 14 else { return }
        go(v.location.x < width / 3 ? -1 : 1, tapped: true)
    }
}

// MARK: - Head

/// Mono label, then close as a glass circle.
struct StoryHead: View {
    let label: String
    let name: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .font(.geistMono(11, .medium, relativeTo: .caption2))
                .tracking(1.43)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .cwGlassCircle()
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close \(name)")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
    }
}

// MARK: - Type

extension View {
    /// `.k`: mono 11 caps, 0.14 em, at 72%. Labels, running heads, meta lines.
    func storyKicker(_ opacity: Double = 0.72) -> some View {
        font(.geistMono(11, .medium, relativeTo: .caption2)).tracking(1.54).textCase(.uppercase).opacity(opacity)
            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
    /// Geist 17/25 at 84%.
    func storyBody() -> some View {
        font(.geist(17, relativeTo: .body)).lineSpacing(4).opacity(0.84).fixedSize(horizontal: false, vertical: true)
    }
    /// Book titles inside a chapter.
    func storyTitle(_ size: CGFloat = 22) -> some View {
        font(.geist(size, .bold, relativeTo: .title2)).tracking(-0.03 * size).lineLimit(3).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Moves (one per chapter, entering only)

enum StoryMove { case rise, deal, drop, growX, growY }

private struct StoryEnter: ViewModifier {
    let move: StoryMove
    let delay: Double

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let hidden = !(shown || still)
        let moving = hidden && !reduceMotion
        content
            .opacity(hidden ? 0 : 1)
            .offset(y: moving ? (move == .deal ? 28 : move == .rise ? 18 : move == .drop ? -60 : 0) : 0)
            .scaleEffect(x: moving && move == .growX ? 0.001 : 1,
                         y: moving && move == .growY ? 0.001 : 1,
                         anchor: move == .growY ? .bottom : .leading)
            .onAppear {
                guard hidden else { return }
                let animation: Animation = switch move {
                case _ where reduceMotion: .easeOut(duration: 0.2)
                case .drop: .spring(duration: 0.6, bounce: 0.3).delay(delay)
                case .growX, .growY: .cwOut(0.7).delay(delay)
                default: .cwOut(CW.d4).delay(delay)
                }
                withAnimation(animation) { shown = true }
            }
    }
}

extension View {
    func storyEnter(_ move: StoryMove = .rise, delay: Double = 0.1) -> some View {
        modifier(StoryEnter(move: move, delay: delay))
    }
}

// MARK: - Covers

struct StoryBook: Identifiable {
    let id: String
    let url: String?
    let title: String
    let author: String
}

/// A cover inside a story: the preloaded image when there is one, otherwise
/// the app's cover (typeset when there's no art).
struct StoryCover: View {
    let url: String?
    var title = ""
    var author: String? = nil
    let width: CGFloat
    /// A deeper drop under the cover.
    var deep = false

    @Environment(\.storyCovers) private var covers
    @Environment(\.storyStill) private var still

    var body: some View {
        Group {
            if let url, let image = covers[url] {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: width, height: width * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous))
            } else {
                BookCoverView(url: still ? nil : url, width: width, cornerRadius: CW.coverRadius, title: title, author: author)
            }
        }
        .shadow(color: .black.opacity(deep ? 0.18 : 0), radius: 2, y: 2)
        .shadow(color: .black.opacity(deep ? 0.3 : 0), radius: 14, y: 14)
        .accessibilityLabel(title)
    }
}

// MARK: - Buttons

/// Story buttons in the chapter's own colours: solid (fg on bg) or a line.
struct StoryButtonStyle: ButtonStyle {
    let ground: StoryGround
    var solid = true
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(16, .semibold))
            .tracking(-0.16)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(solid ? ground.bg : ground.fg)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
            .background { if solid { Capsule().fill(ground.fg) } }
            .overlay { if !solid { Capsule().strokeBorder(ground.fg.opacity(0.4), lineWidth: 1.5) } }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.cwOut(CW.d1), value: configuration.isPressed)
    }
}
