import SwiftUI
import UIKit

// "Editions", the Stories kit: each Wrapped month is printed in a pair of inks
// (a deep tone and a bright one) on warm stock, and a Fusion in two inks that
// overprint. The graphics are book objects drawn from the data (spines, a pile,
// a bookmark, a reader card) and Geist Black carries the figures. Used by
// WrappedChapters and FusionChapters; the player is StoryPlayer.

// MARK: - Inks

/// A month's two inks ("A · Duotone"): a deep tone and a bright ink of another
/// hue, at least 6.5:1 together. Chapters swap which one is the ground, and
/// stock is the third, so a month has range without a third colour.
struct StoryInk: Hashable {
    let deep: Color
    let bright: Color
    /// The bright is too close to stock to stand on it alone (under 1.6:1),
    /// so shapes in it get a deep keyline there.
    let light: Bool

    init(deep: UInt32, bright: UInt32, light: Bool = false) {
        self.deep = Color(rgb: deep)
        self.bright = Color(rgb: bright)
        self.light = light
    }

    /// Deep ground, stock type; the bright is the accent.
    var deepGround: StoryGround { StoryGround(bg: deep, fg: StoryGround.paper.bg, dark: true) }
    /// Bright ground, deep type.
    var brightGround: StoryGround { StoryGround(bg: bright, fg: deep, dark: false) }
    /// Stock, deep type. The bright is for shapes only here: it is under 2.3:1 on stock.
    var stockGround: StoryGround { StoryGround(bg: StoryGround.paper.bg, fg: deep, dark: false) }

    static let fiction = StoryInk(deep: 0x2A1433, bright: 0xFF7A45)
    static let crime = StoryInk(deep: 0x0F2A1F, bright: 0x6EE7A8, light: true)
    static let nonFiction = StoryInk(deep: 0x101C46, bright: 0x8EB6FF)
    static let fantasy = StoryInk(deep: 0x221238, bright: 0xC3A4FF)
    static let sciFi = StoryInk(deep: 0x0F2427, bright: 0xD7F548, light: true)
    static let romance = StoryInk(deep: 0x3F0D1F, bright: 0xFFAFCB, light: true)
    static let selfHelp = StoryInk(deep: 0x1D2C9C, bright: 0xFFD34D, light: true)
    static let poetry = StoryInk(deep: 0x141634, bright: 0xFF8B7B)
    private static let all: [StoryInk] = [.fiction, .crime, .nonFiction, .fantasy, .sciFi, .romance, .selfHelp, .poetry]

    /// Fusion's two inks, yours and theirs, with the plain ink for type on them.
    /// They multiply to green where they overlap: the colour you make together.
    static let you = StoryInk(deep: 0x1A1A19, bright: 0xFFD34D, light: true)
    static let them = StoryInk(deep: 0x1A1A19, bright: 0x3D8BFF)
    /// What the two multiply to, for legends.
    static let together = Color(rgb: 0x3D734D)
    /// Under an initial, when a reader has no photo.
    static let youTint = Color(rgb: 0xFFF5D8)
    static let themTint = Color(rgb: 0xD4E6FF)

    /// A shelf name → its inks. Keyword families first, then a stable hash, so a
    /// shelf always prints in the same colours.
    static func forShelf(_ name: String) -> StoryInk {
        let n = name.lowercased()
        let families: [([String], StoryInk)] = [
            (["science fiction", "sci-fi", "scifi", "dystop", "speculative", "cyberpunk"], .sciFi),
            (["mystery", "crime", "thriller", "suspense", "detective", "noir"], .crime),
            (["fantasy", "myth", "fairy", "magic"], .fantasy),
            (["romance", "love"], .romance),
            (["poetry", "poem", "essay", "drama", "horror", "gothic"], .poetry),
            (["self-help", "self help", "business", "psycholog", "productivity", "humor", "humour", "comic", "graphic"], .selfHelp),
            (["history", "biograph", "memoir", "nonfiction", "non-fiction", "science", "politic", "philosoph", "econom", "travel"], .nonFiction),
            (["fiction", "novel", "literary", "classic", "contemporary"], .fiction),
        ]
        for (keys, ink) in families where keys.contains(where: { n.contains($0) }) { return ink }
        guard !n.isEmpty else { return .fiction }
        // djb2, because String.hashValue changes every launch.
        return all[Int(StoryMath.djb2(n) % UInt32(all.count))]
    }
}

// MARK: - Type

extension View {
    /// The boards' line height, a multiple of the font size as in CSS. Geist's
    /// own line box is 1.3 em, so tighter leading needs iOS 26's `lineHeight`;
    /// earlier systems keep the natural, slightly looser leading.
    @ViewBuilder func storyLeading(_ lineHeight: CGFloat, size: CGFloat) -> some View {
        if #available(iOS 26, *) {
            // CSS hangs half the trimmed leading below the last baseline; CoreText doesn't.
            self.lineHeight(.multiple(factor: lineHeight)).padding(.bottom, size * max(0, 1.3 - lineHeight) / 2.5)
        } else {
            self
        }
    }
    /// Display lines: Geist Black, tight (line height 0.96).
    func storyDisplay(_ size: CGFloat = 52, leading: CGFloat = 0.96) -> some View {
        font(.geist(size, .black, relativeTo: .largeTitle)).tracking(-0.045 * size).storyLeading(leading, size: size)
            .lineLimit(5).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
    }
    /// The line under a figure: Geist Medium 19, line height 1.38.
    func storyLine(_ size: CGFloat = 19) -> some View {
        font(.geist(size, .medium, relativeTo: .title3)).tracking(-0.012 * size).lineSpacing(size * 0.08)
            .lineLimit(6).fixedSize(horizontal: false, vertical: true)
    }
    /// A bold line ("pages in August."): Geist Bold, tight.
    func storyBold(_ size: CGFloat = 26) -> some View {
        font(.geist(size, .bold, relativeTo: .title)).tracking(-0.03 * size)
            .lineLimit(3).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
    }
}

/// One line set as large as the width allows (up to `max` pt), so a figure
/// runs edge to edge. Measured once with UIKit, laid out by aspect ratio, so it
/// also fits inside an `ImageRenderer` pass. `display` swaps the drawn string
/// (a count-up) while the size stays fitted to `text`.
struct FitText: View {
    let text: String
    var display: String? = nil
    var max: CGFloat = 240
    var weight: Font.Weight = .black
    var tracking: CGFloat = -0.055
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        let m = Self.metrics(text, weight: weight, tracking: tracking)
        let align = Alignment(horizontal: alignment, vertical: .center)
        GeometryReader { g in
            let size = 100 * g.size.width / m.width
            Text(display ?? text)
                .font(.custom(Font.geistName(weight), fixedSize: size))
                .tracking(tracking * size)
                .lineLimit(1)
                .fixedSize()
                .offset(y: m.nudge * size / 100)
                .frame(width: g.size.width, height: g.size.height, alignment: align)
        }
        .aspectRatio(m.width / m.height, contentMode: .fit)
        .frame(maxWidth: m.width / 100 * max)
        .frame(maxWidth: .infinity, alignment: align)
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    /// At 100 pt: the run's width, a box from cap height to the deepest
    /// descender in the string, and the shift that centres the glyphs in it.
    private static func metrics(_ text: String, weight: Font.Weight, tracking: CGFloat) -> (width: CGFloat, height: CGFloat, nudge: CGFloat) {
        guard let font = UIFont(name: Font.geistName(weight), size: 100) else { return (300, 100, 0) }
        let width = Swift.max(1, (text as NSString).size(withAttributes: [.font: font, .kern: tracking * 100]).width)
        let a = font.ascender, d = -font.descender, cap = font.capHeight
        let below: CGFloat = text.contains { "gjpqy,".contains($0) } ? d : 2
        // The line box (a + d) is centred in a frame of cap + below (+ 2 pt each side);
        // this shift puts the cap top at the frame top.
        return (width, cap + below + 4, (cap - a + d - below) / 2)
    }
}

/// A figure that counts up to `value`, fitted to its final width.
struct FitCount: View {
    let value: Int
    var prefix = ""
    var suffix = ""
    var max: CGFloat = 240
    var alignment: HorizontalAlignment = .leading
    var duration = 0.9
    var delay = 0.15

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Int?

    var body: some View {
        let final = prefix + value.formatted() + suffix
        FitText(text: final, display: prefix + (shown ?? (still || reduceMotion ? value : 0)).formatted() + suffix,
                max: max, alignment: alignment)
            .task {
                guard !still, !reduceMotion, value > 0 else { return }
                try? await Task.sleep(for: .seconds(delay))
                let steps = 30
                for s in 1...steps {
                    let p = Double(s) / Double(steps)
                    shown = Int((Double(value) * (1 - pow(1 - p, 3))).rounded())
                    try? await Task.sleep(for: .seconds(duration / Double(steps)))
                    if Task.isCancelled { return }
                }
                shown = value
            }
    }
}

// MARK: - Loops

/// A strip that drifts sideways forever (two copies, wrapped). Still in share
/// renders and under reduced motion.
struct Marquee<Content: View>: View {
    var speed: CGFloat = 24
    var reverse = false
    @ViewBuilder let content: Content

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lap: CGFloat = 0

    var body: some View {
        TimelineView(.animation(paused: still || reduceMotion)) { tl in
            let t = CGFloat(tl.date.timeIntervalSinceReferenceDate)
            let x = lap > 0 && !still && !reduceMotion ? (t * speed).truncatingRemainder(dividingBy: lap) : 0
            HStack(spacing: 0) {
                content.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { lap = $0 }
                content
            }
            .fixedSize()
            .offset(x: reverse ? x - lap : -x)
        }
        // minWidth 0: without it the frame grows to the two laps' width and widens the page.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// The month's real covers drifting past: the volume's cover illustration.
struct CoverBand: View {
    let books: [StoryBook]
    var coverWidth: CGFloat = 104
    var speed: CGFloat = 18

    var body: some View {
        Marquee(speed: speed) {
            HStack(spacing: 12) {
                ForEach(Array(lap.enumerated()), id: \.offset) { _, b in
                    StoryCover(url: b.url, title: b.title, author: b.author, width: coverWidth, deep: true)
                }
            }
            .padding(.trailing, 12)
            .padding(.vertical, 24)
        }
    }

    /// Six covers a lap at least, so the band never shows a gap.
    private var lap: [StoryBook] {
        guard !books.isEmpty else { return [] }
        var out = books
        while out.count < 6 { out += books }
        return out
    }
}

/// A band of mono caps scrolling across the full width.
struct TickerBand: View {
    let text: String
    let bg: Color
    let fg: Color
    var height: CGFloat = 40

    var body: some View {
        Marquee(speed: 30) {
            Text(String(repeating: text + "   ·   ", count: 4))
                .font(.geistMono(13, .semibold))
                .tracking(2)
                .textCase(.uppercase)
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: height)
        .background(bg)
        .accessibilityHidden(true)
    }
}

// MARK: - Book objects

/// A book standing on a shelf, title down the spine (top to bottom, as a
/// shelf reads), an optional figure across its foot.
struct Spine: View {
    let label: String
    var small: String? = nil
    var fill: Color
    var text: Color
    var width: CGFloat
    var height: CGFloat
    var stroke: Color? = nil
    var font: Font = .geist(17, .bold)
    var smallFont: Font = .geistMono(11, .semibold)
    var rulesTop: CGFloat = 10

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        shape
            .fill(fill)
            .overlay { if let stroke { shape.strokeBorder(stroke, lineWidth: 2) } }
            .overlay(alignment: .top) {
                // Two printed rules near the head of the spine.
                VStack(spacing: 3.5) {
                    Rectangle().frame(height: 1.5)
                    Rectangle().frame(height: 1.5)
                }
                .opacity(0.5)
                .padding(.horizontal, width * 0.18)
                .padding(.top, rulesTop)
                .opacity(width >= 18 ? 1 : 0)
            }
            .overlay {
                if width >= 20, height > 60, !label.isEmpty {
                    Text(label)
                        .font(font)
                        .textCase(.uppercase)
                        .tracking(0.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .frame(width: height - (small == nil ? 34 : 50))
                        .rotationEffect(.degrees(90))
                        .offset(y: small == nil ? 6 : -2)
                }
            }
            .overlay(alignment: .bottom) {
                if let small {
                    Text(small).font(smallFont).lineLimit(1).minimumScaleFactor(0.6).padding(.bottom, 10).padding(.horizontal, 2)
                }
            }
            .foregroundStyle(text)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// The plank under a row of spines.
struct ShelfPlank: View {
    var body: some View {
        Rectangle().fill(.foreground).frame(height: 3).padding(.horizontal, -6).accessibilityHidden(true)
    }
}

/// A book lying flat, spine out: one slab of the page pile.
struct BookSlab: View {
    let title: String
    let detail: String
    var fill: Color
    var text: Color
    var stroke: Color? = nil
    var height: CGFloat = 46

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        shape
            .fill(fill)
            .overlay { if let stroke { shape.strokeBorder(stroke, lineWidth: 1.5) } }
            .overlay {
                HStack(spacing: 10) {
                    Rectangle().frame(width: 1.5).padding(.vertical, height * 0.22).opacity(0.7)
                    Text(title).font(.geist(height < 30 ? 12 : 15, .bold)).textCase(.uppercase).tracking(0.75)
                    Spacer(minLength: 8)
                    Text(detail).font(.geistMono(height < 30 ? 9 : 11, .medium)).tracking(0.9).textCase(.uppercase)
                    Rectangle().frame(width: 1.5).padding(.vertical, height * 0.22).opacity(0.7)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(text)
                .padding(.horizontal, 14)
            }
            .frame(height: height)
    }
}

/// A bookmark ribbon: the free end, notched, sticks out of the top of the book.
struct BookmarkShape: Shape {
    var notch: CGFloat = 12

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY + notch))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A rubber stamp: mono caps in a keyline, a little crooked.
struct Stamp: View {
    let text: String
    var color: Color? = nil
    var fill: Color? = nil
    /// The keyline; defaults to the text colour.
    var border: Color? = nil
    var angle: Double = 0
    var size: CGFloat = 11

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Text(text)
            .font(.geistMono(size, .semibold))
            .tracking(size * 0.1)
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.horizontal, size * 0.75)
            .padding(.vertical, size * 0.5)
            .background { if let fill { shape.fill(fill) } }
            .overlay { shape.strokeBorder((border ?? color).map(AnyShapeStyle.init) ?? AnyShapeStyle(.foreground), lineWidth: 1.5) }
            .foregroundStyle(color.map(AnyShapeStyle.init) ?? AnyShapeStyle(.foreground))
            .rotationEffect(.degrees(angle))
    }
}

/// Five stars, whole or half.
struct StoryStars: View {
    let rating: Double
    var size: CGFloat = 26

    var body: some View {
        HStack(spacing: size * 0.24) {
            ForEach(0..<5, id: \.self) { i in
                let v = rating - Double(i)
                Image(systemName: v >= 0.75 ? "star.fill" : v >= 0.25 ? "star.leadinghalf.filled" : "star")
                    .font(.system(size: size, weight: .semibold))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(rating.formatted()) of 5 stars")
    }
}

/// 24 bars round a clock face, midnight at the top; the three busiest hours in the accent.
struct HourDial: View {
    let hours: [Int]
    let accent: Color
    var size: CGFloat = 290

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        let busiest = Set(hours.indices.sorted { hours[$0] > hours[$1] }.prefix(3).filter { hours[$0] > 0 })
        let r0 = size * 0.2, r1 = size * 0.45
        let on = grown || still || reduceMotion
        ZStack {
            Circle().strokeBorder(.foreground.opacity(0.2), lineWidth: 1).frame(width: r0 * 2 - 10, height: r0 * 2 - 10)
            ForEach(0..<24, id: \.self) { i in
                let v = CGFloat(Swift.min(100, Swift.max(0, i < hours.count ? hours[i] : 0))) / 100
                let len = Swift.max(5, (r1 - r0) * v)
                Capsule()
                    .fill(busiest.contains(i) ? AnyShapeStyle(accent) : AnyShapeStyle(.foreground.opacity(0.3)))
                    .frame(width: size * 0.031, height: len)
                    .scaleEffect(y: on ? 1 : 0.001, anchor: .bottom)
                    .animation(reduceMotion ? nil : .cwOut(0.55).delay(0.15 + Double(i) * 0.03), value: grown)
                    .offset(y: -(r0 + len / 2))
                    .rotationEffect(.degrees(Double(i) * 15))
            }
            Image(systemName: symbol)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.foreground, accent)
                .font(.system(size: size * 0.1, weight: .semibold))
            ForEach(0..<4, id: \.self) { k in
                Text(["12 AM", "6 AM", "NOON", "6 PM"][k])
                    .font(.geistMono(10, .medium))
                    .tracking(1)
                    .opacity(0.6)
                    .fixedSize()
                    .offset(x: [0, r1 + 30, 0, -(r1 + 30)][k], y: [-(r1 + 22), 0, r1 + 22, 0][k])
            }
        }
        .frame(width: size, height: size)
        .onAppear { grown = true }
        .accessibilityHidden(true)
    }

    /// Moon for late peaks, sunrise for early ones.
    private var symbol: String {
        let peak = hours.indices.max { hours[$0] < hours[$1] } ?? 22
        switch peak {
        case 5...10: return "sunrise.fill"
        case 11...16: return "sun.max.fill"
        case 17...19: return "sunset.fill"
        default: return "moon.stars.fill"
        }
    }
}

// MARK: - Fusion: two inks

/// Your ink and theirs as two discs that slide together and overprint
/// (multiply). The overlap grows with the score; faces sit on the outer rims.
struct Overprint: View {
    let score: Int
    var diameter: CGFloat = 210
    var me: FusionPerson? = nil
    var them: FusionPerson? = nil
    var meImage: UIImage? = nil
    var themImage: UIImage? = nil
    var meet = true
    var face: CGFloat = 46
    var ring: Color = StoryGround.paper.bg
    /// Centre-to-centre distance, when a mark needs a fixed look.
    var gap: CGFloat? = nil

    @Environment(\.storyStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var met = false

    /// Centre-to-centre distance for a score: touching at 0, nearly one disc at 100.
    static func separation(_ score: Int, diameter: CGFloat) -> CGFloat {
        diameter * (1.02 - 0.82 * CGFloat(Swift.min(100, Swift.max(0, score))) / 100)
    }

    var body: some View {
        let sep = gap ?? Self.separation(score, diameter: diameter)
        let apart = meet && !met && !still && !reduceMotion
        let d = apart ? sep + diameter * 0.45 : sep
        ZStack {
            Circle().fill(StoryInk.you.bright).frame(width: diameter, height: diameter).offset(x: -d / 2)
            Circle().fill(StoryInk.them.bright).frame(width: diameter, height: diameter).offset(x: d / 2)
                .blendMode(.multiply)
        }
        .compositingGroup()
        .overlay {
            if let me, let them {
                ZStack {
                    InkFace(person: me, image: meImage, tint: StoryInk.youTint, size: face)
                        .padding(3).background(ring, in: Circle())
                        .offset(x: -(d / 2 + diameter / 2 - face * 0.28))
                    InkFace(person: them, image: themImage, tint: StoryInk.themTint, size: face)
                        .padding(3).background(ring, in: Circle())
                        .offset(x: d / 2 + diameter / 2 - face * 0.28)
                }
            }
        }
        .frame(width: diameter + sep, height: diameter)
        .onAppear {
            guard apart else { return }
            withAnimation(.spring(duration: 1.0, bounce: 0.3).delay(0.25)) { met = true }
        }
        .accessibilityElement()
        .accessibilityLabel(me.flatMap { m in them.map { "\(m.first) and \($0.first), \(score)%" } } ?? "\(score)%")
    }
}

/// A reader's face on a Fusion print: the photo, else their initial on a tint of their ink.
struct InkFace: View {
    let person: FusionPerson
    var image: UIImage? = nil
    let tint: Color
    let size: CGFloat

    @Environment(\.storyStill) private var still

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let url = person.avatarURL, !url.isEmpty, !still {
                AvatarView(url: url, size: size, name: person.name.isEmpty ? person.username : person.name)
            } else {
                Text(person.initial)
                    .font(.geist(size * 0.4, .bold))
                    .foregroundStyle(StoryGround.ink.bg)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

// MARK: - Motion

/// The page turn: the page swings off its spine edge, shading as it goes.
private struct PageTurn: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .overlay(Color.black.opacity(0.34 * progress).ignoresSafeArea().allowsHitTesting(false))
            .rotation3DEffect(.degrees(-90 * progress), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.4)
    }
}

/// The page underneath lifts out of the turning page's shadow.
private struct PageShade: ViewModifier {
    let amount: Double

    func body(content: Content) -> some View {
        content.overlay(Color.black.opacity(amount).ignoresSafeArea().allowsHitTesting(false))
    }
}

extension AnyTransition {
    static var pageTurnAway: AnyTransition { .modifier(active: PageTurn(progress: 1), identity: PageTurn(progress: 0)) }
    static var pageUnderneath: AnyTransition { .modifier(active: PageShade(amount: 0.34), identity: PageShade(amount: 0)) }
}

/// One face of a two-sided card at `angle` (0 back up … 180 face up). Animatable,
/// so the faces swap exactly when the card is edge on.
struct FlipFace: ViewModifier, Animatable {
    var angle: Double
    let front: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(front ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .opacity((angle < 90) != front ? 1 : 0)
    }
}

// MARK: - Share pill

/// "Share this page" / "Share our card": a solid capsule in the page's colours.
struct StorySharePill: View {
    let title: String
    let ground: StoryGround
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                Text(title).font(.geist(15, .semibold)).tracking(-0.15)
            }
            .foregroundStyle(ground.bg)
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(ground.fg, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The mark

/// The Paperboxd mark in the current foreground.
struct StoryMark: View {
    var width: CGFloat = 22

    var body: some View {
        Image("PaperboxdMark").renderingMode(.template).resizable().scaledToFit()
            .frame(width: width, height: width * 0.72)
            .accessibilityHidden(true)
    }
}
