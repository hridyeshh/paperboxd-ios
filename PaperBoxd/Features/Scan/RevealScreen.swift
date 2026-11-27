import SwiftUI

/// 03 — Reveal (AppScanResult 01–02). On surface: the cover lifts in, the ink
/// ring fills, the number counts up, then the verdict says the band in words.
/// The ring is ink at every score; there are no score colours.
struct RevealScreen: View {
    let result: ScanResult
    let onBreakdown: () -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringProgress: CGFloat = 0
    @State private var coverIn = false
    @State private var verdictIn = false

    var body: some View {
        VStack(spacing: 0) {
            header
            // Centred when it fits; scrolls at large Dynamic Type.
            ViewThatFits(in: .vertical) {
                middle
                ScrollView { middle.padding(.vertical, 16) }
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: 14) {
                Button(action: onBreakdown) {
                    HStack(spacing: 8) { Text("See the breakdown"); Image(systemName: "chevron.down") }
                }
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                ScansRemainingFooter()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .opacity(verdictIn ? 1 : 0)
        }
        .background(Color.surface.ignoresSafeArea())
        .sensoryFeedback(.impact(flexibility: .soft), trigger: verdictIn)
        .onAppear(perform: animateIn)
    }

    private var middle: some View {
        VStack(spacing: 0) {
            BookCoverView(url: result.coverURL, width: 74, cornerRadius: 0,
                          title: result.title, author: result.author)
                .opacity(coverIn ? 1 : 0)
                .offset(y: coverIn || reduceMotion ? 0 : 14)
                .padding(.bottom, 28)
                .accessibilityHidden(true)

            ring

            Group {
                Text(result.verdict)
                    .font(.geist(27, .semibold, relativeTo: .title))
                    .tracking(-0.81)
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 28)
                    .padding(.top, 26)
                Text(result.verdictSub)
                    .font(.geist(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink2)
                    .padding(.horizontal, 36)
                    .padding(.top, 10)
                // AI-content disclosure: the score/verdict come from an LLM. Backs
                // the ToS AI-generated-content clause.
                Text("AI-generated · may be inaccurate")
                    .cw(.label)
                    .foregroundStyle(Color.muted)
                    .padding(.top, 14)
            }
            .multilineTextAlignment(.center)
            .opacity(verdictIn ? 1 : 0)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Group {
                Text("Match score")
                Spacer()
                Text("for you")
            }
            .cw(.label)
            .foregroundStyle(Color.muted)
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
        .frame(minHeight: 52)
        .padding(.leading, 24)
        .padding(.trailing, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private var ring: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack {
            Circle().stroke(Color.surface3, lineWidth: 8)
            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            HStack(alignment: .top, spacing: 2) {
                CountUpText(target: result.matchScore, duration: reduceMotion ? 0 : 1.4,
                            font: .geistMono(60, .medium, relativeTo: .largeTitle),
                            color: Color.ink, grouping: false)
                    .tracking(-1.8)
                Text("/100").font(.geistMono(14)).foregroundStyle(Color.muted).padding(.top, 8)
            }
        }
        .frame(width: 168, height: 168)
        .padding(20)
        .background(Color.paper, in: shape)
        .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
        // A fixed figure: the number may grow only so far inside its ring.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Match score \(result.matchScore) out of 100")
    }

    private func animateIn() {
        if reduceMotion {
            ringProgress = CGFloat(result.matchScore) / 100
            withAnimation(.easeInOut(duration: 0.2)) { coverIn = true; verdictIn = true }
            return
        }
        withAnimation(.cwOut(0.5)) { coverIn = true }
        withAnimation(.cwOut(1.4).delay(0.3)) { ringProgress = CGFloat(result.matchScore) / 100 }
        // Set late (not a delayed animation) so the soft haptic lands with the words.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.cwOut(0.6)) { verdictIn = true }
        }
    }
}
