import SwiftUI

/// The sign-in wall (AppAuth 01), as on the web's auth panel: real covers
/// drifting in four tilted columns behind one line and one button. Always
/// night, whatever the scheme. The board's live "X finished Y" pill was
/// dropped at the user's request.
struct WelcomeView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Every book you’ve ever read, in one wall.")
                    .font(.geist(32, .semibold, relativeTo: .largeTitle))
                    .tracking(-0.04 * 32)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    // Large type climbs above the dark foot of the shade; the halo keeps it legible.
                    .shadow(color: Color.paper.opacity(0.7), radius: 14)
                Button("Get started") { viewModel.switchTo(.register) }
                    .buttonStyle(CWButtonStyle(fullWidth: true))
                CWLinkButton("Already have an account? Sign in") { viewModel.switchTo(.login) }
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 72) // clears the wordmark when large type scrolls
            .padding(.bottom, 8)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .alignment) // short content sits at the foot
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background { CoverWall().ignoresSafeArea() }
        .overlay(alignment: .topLeading) {
            Wordmark(size: 17)
                .padding(.leading, CW.gutter)
                .padding(.top, 10)
        }
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Cover wall

/// The web's AUTH_BOOK_COVERS (`components/ui/auth/auth-book-columns.tsx`):
/// four columns at −6° and 1.12×, alternate columns rising (64 s a loop) and
/// falling (72 s). Images only, no captions; reduced motion stands them still.
/// The covers ship in `Assets.xcassets/Wall` (from openlibrary's -L size) so the
/// wall is full on the first frame, offline too. 9780061935466 was dropped:
/// openlibrary only has a 1×1 placeholder for it.
private struct CoverWall: View {
    private static let covers: [String] = [
        "9780439708180", "9780451524935", "9780743273565", "9780141439518",
        "9780062315007", "9780441013593", "9780439023481", "9780345391803", "9781451626650",
        "9780385490818", "9781451673319", "9780062316097", "9780307588371", "9780307454546",
        "9780316769174", "9780060850524", "9780307387899", "9781594631931", "9780375842207",
        "9780316160179", "9780679745587", "9780156027328", "9780307474278", "9781524763138",
        "9780399590504", "9781594483851", "9780618640157", "9780486415871", "9780385737951",
        "9780439064873", "9780439136365",
    ].map { "wall-\($0)" }

    private static let columns: [[String]] = (0..<4).map { k in
        covers.indices.filter { $0 % 4 == k }.map { covers[$0] }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 10
            let width = geo.size.width + 80
            let colW = (width - gap * 3) / 4
            // Driven by the clock, not an implicit repeatForever (which never
            // started reliably here). Only the offsets change per frame; the
            // columns themselves aren't re-evaluated.
            TimelineView(.animation(paused: reduceMotion)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(alignment: .top, spacing: gap) {
                    ForEach(0..<4, id: \.self) { k in
                        let rising = k % 2 == 0
                        let period: Double = rising ? 64 : 72
                        let p = reduceMotion ? 0 : CGFloat(t.truncatingRemainder(dividingBy: period) / period)
                        let setH = (colW * 1.5 + gap) * CGFloat(Self.columns[k].count) // one copy of this column
                        CoverColumn(names: Self.columns[k], width: colW, gap: gap)
                            .offset(y: rising ? -p * setH : (p - 1) * setH)
                    }
                }
                .frame(width: width, height: geo.size.height + 120, alignment: .top)
                .rotationEffect(.degrees(-6))
                .scaleEffect(1.12)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .clipped()
        .background(Color.paper)
        .overlay(shade)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dark at the top for the wordmark, darker at the foot for the type (AA).
    private var shade: some View {
        LinearGradient(stops: [
            .init(color: Color.paper.opacity(0.7), location: 0),
            .init(color: Color.paper.opacity(0.1), location: 0.26),
            .init(color: Color.paper.opacity(0.2), location: 0.48),
            .init(color: Color.paper.opacity(0.94), location: 0.76),
            .init(color: Color.paper, location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// One column with two copies of its covers stacked, so drifting one copy's
/// height loops without a seam.
private struct CoverColumn: View {
    let names: [String]
    let width: CGFloat
    let gap: CGFloat

    var body: some View {
        VStack(spacing: gap) {
            ForEach(Array((names + names).enumerated()), id: \.offset) { _, name in
                Image(name)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: width * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous))
            }
        }
    }
}
