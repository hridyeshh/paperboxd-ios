import Combine
import SwiftUI

// MARK: - Aha loading

/// AppOnboarding 04: the cat loop in ink on paper while the first match is
/// found; the caption steps once a second. Held at least 3 s by the model.
struct AhaLoadingView: View {
    @State private var stage = 0
    private let captions = ["Reading your taste", "Checking the shelves", "Picking the one"]
    private let timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 24)
            Text("Almost there").cw(.label).foregroundStyle(Color.muted)
            CatAnimationView(asset: "CatPlayFrames")
                .frame(width: 240, height: 160)
            Text("Finding your\nfirst book…").cw(.title1).foregroundStyle(Color.ink)
            Text("Matching your picks against the shelves.").cw(.callout).foregroundStyle(Color.muted)
            LoadingDots().padding(.top, 8)
            Text(captions[stage])
                .cw(.label)
                .foregroundStyle(Color.muted)
                .id(stage)
                .transition(.opacity)
            Spacer(minLength: 24)
            Text("Hang tight").cw(.label).foregroundStyle(Color.muted)
                .padding(.bottom, 20)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onReceive(timer) { _ in
            withAnimation(.cwOut(CW.d3)) { stage = min(stage + 1, captions.count - 1) }
        }
    }
}

/// Three 5 pt ink dots breathing .14 → .55, 0.96 s, 0.16 s apart (`a-dots`).
/// Reduced motion: still at .4.
private struct LoadingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    let phase = ((t - Double(i) * 0.16) / 0.96).truncatingRemainder(dividingBy: 1)
                    let wave = (1 - cos(phase * 2 * .pi)) / 2 // 0 → 1 → 0
                    Circle().fill(Color.ink)
                        .frame(width: 5, height: 5)
                        .opacity(reduceMotion ? 0.4 : 0.14 + 0.41 * wave)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Aha reveal

/// AppOnboarding 05: the first match turns over into place (the web's Turn
/// over, 680 ms) with a success haptic. Save puts it on Want to read; Show me
/// another deals the next pick; Skip goes home.
struct AhaRevealView: View {
    @ObservedObject var viewModel: OnboardingViewModel
    @State private var shown = false

    private var reason: String? {
        let labels = Genre.all.filter { viewModel.selectedGenres.contains($0.id) }.prefix(2).map(\.label)
        return labels.isEmpty ? nil : "Picked from " + labels.joined(separator: " · ")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Your first match").cw(.label).foregroundStyle(Color.muted)
                Text("You'll love\nthis!").cw(.title1).foregroundStyle(Color.ink)
                if let book = viewModel.currentAhaBook {
                    TurningCover(book: book)
                        .id(book.id)
                        .padding(.top, 18)
                        .padding(.bottom, 14)
                    Text(book.title).cw(.title3).foregroundStyle(Color.ink)
                    Text("by \(book.authorLine)").cw(.callout).foregroundStyle(Color.muted)
                    if let reason {
                        StatusPill(text: reason).padding(.top, 10)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, CW.gutter)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .onAppear { shown = true }
        .sensoryFeedback(.success, trigger: shown)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let err = viewModel.errorMessage {
                Text(err).cw(.footnote).foregroundStyle(Color.danger).multilineTextAlignment(.center)
            }
            Button("Save to my shelves") {
                Task { await viewModel.saveToShelf() }
            }
            .buttonStyle(CWButtonStyle(fullWidth: true, loading: viewModel.isAddingBook))
            .disabled(viewModel.isAddingBook)
            Button("Show me another") { viewModel.showAnother() }
                .buttonStyle(CWButtonStyle(kind: .line, fullWidth: true))
                .disabled(viewModel.isAddingBook)
            CWLinkButton("Skip to home") { viewModel.skipAha() }
                .disabled(viewModel.isAddingBook)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Color.paper)
    }
}

/// A 168 pt cover at sh-2 that turns over from its edge when it appears; a
/// new pick is a new view, so it turns too. Reduced motion fades it in.
private struct TurningCover: View {
    let book: RecBook
    @State private var turned = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BookCoverView(url: book.coverURL, width: 168, cornerRadius: 0,
                      title: book.title, author: book.authorLine, lifted: true)
            .rotation3DEffect(.degrees(reduceMotion || turned ? 0 : -90), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .opacity(!reduceMotion || turned ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .easeInOut(duration: CW.d2) : .cwOut(0.68)) { turned = true }
            }
    }
}

// MARK: - Cat animation

/// Plays a pre-drawn cat loop (the CatPlayFrames data set) at its own 30fps.
/// Frames are vector shapes exported from the design rig, so they stay sharp at any size.
struct CatAnimationView: View {
    let asset: String
    @State private var clip: CatClip?
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30)) { timeline in
            Canvas { ctx, size in
                guard let clip, !clip.frames.isEmpty else { return }
                let elapsed = max(0, timeline.date.timeIntervalSince(start))
                let index = reduceMotion ? 0 : Int(elapsed * clip.fps) % clip.frames.count
                let vb = clip.viewBox
                let s = min(size.width / vb.width, size.height / vb.height)
                ctx.translateBy(x: (size.width - vb.width * s) / 2, y: (size.height - vb.height * s) / 2)
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -vb.minX, y: -vb.minY)
                for shape in clip.frames[index] {
                    ctx.fill(shape.path, with: .color(shape.color))
                }
            }
        }
        .task {
            clip = await CatClipStore.shared.clip(asset)
            start = Date()
        }
        .accessibilityHidden(true)
    }
}

actor CatClipStore {
    static let shared = CatClipStore()
    private var clips: [String: CatClip] = [:]

    func clip(_ name: String) -> CatClip? {
        if let cached = clips[name] { return cached }
        guard let data = NSDataAsset(name: name)?.data, let clip = CatClip(data: data) else { return nil }
        clips[name] = clip
        return clip
    }

    func preload(_ names: [String]) {
        for name in names { _ = clip(name) }
    }
}

/// `.frames` format: header `fps=30 vb=x,y,w,h colors=151513,FFFFFF,ECE7DD frames=N`, then one
/// line per frame of `|`-joined shapes, each a colour index followed by an SVG path using M/L/l/z.
struct CatClip {
    struct Piece {
        let color: Color
        let path: Path
    }

    let fps: Double
    let viewBox: CGRect
    let frames: [[Piece]]

    init?(data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var lines = text.split(separator: "\n")
        guard !lines.isEmpty else { return nil }
        var fps = 30.0, viewBox = CGRect(x: 0, y: 0, width: 1, height: 1), colors: [Color] = []
        for field in lines.removeFirst().split(separator: " ") {
            let kv = field.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "fps": fps = Double(kv[1]) ?? 30
            case "vb":
                let n = kv[1].split(separator: ",").compactMap { Double($0) }
                if n.count == 4 { viewBox = CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) }
            case "colors": colors = kv[1].split(separator: ",").map(Self.token)
            default: break
            }
        }
        self.fps = fps
        self.viewBox = viewBox
        self.frames = lines.map { line in
            line.split(separator: "|").compactMap { piece in
                guard let index = piece.first?.wholeNumberValue, index < colors.count else { return nil }
                return Piece(color: colors[index], path: Self.path(piece.dropFirst()))
            }
        }
    }

    /// The rig's ink, paper and fur shade become Cover Wall tokens, so the cat
    /// draws ink on paper (and follows dark mode); the frame files stay as shipped.
    private static func token(_ hex: Substring) -> Color {
        switch hex.uppercased() {
        case "151513": .ink
        case "FFFFFF": .surface
        case "ECE7DD": .surface2
        default: .ink  // the frames hold only the three above
        }
    }

    private static func path(_ d: Substring) -> Path {
        var path = Path()
        var command: UInt8 = 77  // M
        var current = CGPoint.zero
        var pendingX: Double?
        let bytes = d.utf8
        var i = bytes.startIndex
        while i < bytes.endIndex {
            let c = bytes[i]
            switch c {
            case 77, 76, 108:  // M L l
                command = c
                i = bytes.index(after: i)
            case 90, 122:      // Z z
                path.closeSubpath()
                i = bytes.index(after: i)
            case 32, 44:       // space ,
                i = bytes.index(after: i)
            default:
                let tokenStart = i
                var negative = false
                if c == 45 { negative = true; i = bytes.index(after: i) }
                var whole = 0.0, fraction = 0.0, scale = 1.0, dot = false
                while i < bytes.endIndex {
                    let digit = bytes[i]
                    if digit >= 48 && digit <= 57 {
                        if dot { scale /= 10; fraction += Double(digit - 48) * scale }
                        else { whole = whole * 10 + Double(digit - 48) }
                    } else if digit == 46 && !dot {
                        dot = true
                    } else {
                        break
                    }
                    i = bytes.index(after: i)
                }
                if i == tokenStart { i = bytes.index(after: i); continue }
                let value = negative ? -(whole + fraction) : whole + fraction
                guard let x = pendingX else { pendingX = value; continue }
                pendingX = nil
                switch command {
                case 77:
                    current = CGPoint(x: x, y: value)
                    path.move(to: current)
                    command = 76
                case 76:
                    current = CGPoint(x: x, y: value)
                    path.addLine(to: current)
                default:
                    current = CGPoint(x: current.x + x, y: current.y + value)
                    path.addLine(to: current)
                }
            }
        }
        return path
    }
}
