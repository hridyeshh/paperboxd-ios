import SwiftUI

/// 04 — Breakdown (AppScanResult 03–05). The calm end: surface, hairlines, the
/// crowd's rating against yours, a thin ink radar that draws in, and plain
/// reasons. One tap puts it on the TBR.
struct BreakdownScreen: View {
    let result: ScanResult
    let onClose: () -> Void

    @EnvironmentObject private var appState: AppState
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum TBRState: Equatable { case idle, loading, added, failed }
    @State private var tbrState: TBRState = .idle
    @State private var toast: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header
                compareRow
                breaksDown
                whySection
                sourcesCaption
                ScansRemainingFooter()
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 26)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color.surface.ignoresSafeArea())
        .cwToast($toast)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .background(Color.surface)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .sensoryFeedback(.success, trigger: tbrState) { _, new in new == .added }
    }

    // MARK: - Header

    private var header: some View {
        // Stacks at accessibility sizes so the title never wraps by the letter.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                                  : AnyLayout(HStackLayout(spacing: 18))
        return layout {
            BookCoverView(url: result.coverURL, width: 62, cornerRadius: 0,
                          title: result.title, author: result.author)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(result.title)
                    .font(.geist(21, .semibold, relativeTo: .title2))
                    .tracking(-0.42)
                    .foregroundStyle(Color.ink)
                    .lineLimit(3)
                Text(result.author).cw(.footnote).foregroundStyle(Color.muted)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text("\(result.matchScore)").font(.geistMono(34, relativeTo: .largeTitle)).foregroundStyle(Color.ink)
                Text("match").cw(.label).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Internet vs you (hairline split)

    private var compareRow: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("The internet").cw(.label).foregroundStyle(Color.muted)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(result.internetRating.map { String(format: "%.2f", $0) } ?? "—")
                        .font(.geistMono(22, relativeTo: .title2)).foregroundStyle(Color.ink)
                    Text("★ avg").cw(.footnote).foregroundStyle(Color.ink2)
                }
                Text("\(result.ratingsCount ?? "—") ratings").cw(.caption).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 18)
            .accessibilityElement(children: .combine)

            Rectangle().fill(Color.line).frame(width: 1)

            VStack(alignment: .leading, spacing: 8) {
                Text("For you").cw(.label).foregroundStyle(Color.muted)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(result.matchScore)").font(.geistMono(22, relativeTo: .title2)).foregroundStyle(Color.ink)
                    Text("/100").cw(.footnote).foregroundStyle(Color.ink2)
                }
                Text(result.verdict.lowercased()).cw(.caption).foregroundStyle(Color.muted).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 18)
            .padding(.leading, 20)
            .accessibilityElement(children: .combine)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    // MARK: - Radar

    private var breaksDown: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How it breaks down").cw(.label).foregroundStyle(Color.muted)
            RadarChart(dimensions: result.dimensions)
        }
    }

    // MARK: - Why for you

    private var whySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Why this score, for you").cw(.label).foregroundStyle(Color.muted)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(result.reasons.indices, id: \.self) { i in
                    let r = result.reasons[i]
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: r.ok ? "checkmark" : "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(r.ok ? Color.ink : Color.muted)
                            .frame(width: 16)
                            .accessibilityLabel(r.ok ? "Fits" : "Doesn't fit")
                        Text(r.text)
                            .font(.geist(14, relativeTo: .subheadline))
                            .lineSpacing(3)
                            .foregroundStyle(r.ok ? Color.ink : Color.ink2)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var sourcesCaption: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 12)).accessibilityHidden(true)
            Text("reddit · web reviews · your shelf of \(result.shelfCount) books").cw(.label)
        }
        .foregroundStyle(Color.muted)
    }

    /// Pinned action bar: Add to TBR, "not for me" (closes, logs nothing), share.
    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button {
                Task { await addToTBR() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: tbrState == .added ? "checkmark" : "plus")
                    Text(tbrState == .added ? "Added to TBR" : "Add to TBR")
                }
            }
            .buttonStyle(CWButtonStyle(kind: tbrState == .added ? .soft : .ink, fullWidth: true,
                                       loading: tbrState == .loading))
            // Not .disabled: the added state reads settled, not faded.
            .allowsHitTesting(tbrState != .loading && tbrState != .added)
            .accessibilityLabel(tbrState == .loading ? "Adding to TBR" : tbrState == .added ? "Added to TBR" : "Add to TBR")

            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(CWButtonStyle(kind: .line, icon: true))
            .accessibilityLabel("Not for me")

            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .medium))
            }
            .buttonStyle(CWButtonStyle(kind: .line, icon: true))
            .accessibilityLabel("Share")
        }
        .padding(.horizontal, 26)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    /// Text shared from the breakdown — book, personal match, and app attribution.
    private var shareText: String {
        "\(result.title) by \(result.author) — scored \(result.matchScore)/100 for me on PaperBoxd. \(result.oneLine)"
    }

    /// Adds the scanned book to the reader's TBR. The backend resolves the book by
    /// ISBN and auto-creates it from ISBNdb if it isn't cached yet.
    private func addToTBR() async {
        guard tbrState != .loading, tbrState != .added else { return }
        guard let username = appState.currentUser?.username, !result.isbn.isEmpty else {
            toast = "Sign in to save books"
            return
        }
        tbrState = .loading
        do {
            let _: Empty = try await APIClient.shared.request(
                path: Endpoints.addToBookshelf(username: username),
                method: .post,
                body: ["isbn": result.isbn, "status": "to-read"],
                requiresAuth: true
            )
            tbrState = .added
            toast = "Added to your TBR"
        } catch let e as APIError {
            tbrState = .failed
            toast = e.errorDescription
        } catch {
            tbrState = .failed
            toast = "Couldn't add — try again"
        }
    }
}

// MARK: - Radar chart

/// Five axes, rings and spokes in line-2, the shape in ink at 8% with a 2 pt
/// ink edge that draws in over 0.9 s (whole under reduced motion).
struct RadarChart: View {
    let dimensions: [ScanResult.Dimension]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width, geo.size.height) / 2 * 0.7
            ZStack {
                ForEach(1...4, id: \.self) { ring in
                    RadarPolygon(sides: dimensions.count, scale: CGFloat(ring) / 4)
                        .stroke(Color.line2, lineWidth: 1)
                }
                RadarSpokes(sides: dimensions.count).stroke(Color.line2, lineWidth: 1)
                RadarDataPolygon(values: dimensions.map { $0.value })
                    .fill(Color.ink.opacity(0.08 * drawn))
                RadarDataPolygon(values: dimensions.map { $0.value })
                    .trim(from: 0, to: drawn)
                    .stroke(Color.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round))

                ForEach(dimensions.indices, id: \.self) { i in
                    let a = RadarChart.angle(i, dimensions.count)
                    Text(dimensions[i].name)
                        .font(.geistMono(10, .medium, relativeTo: .caption2))
                        .foregroundStyle(Color.muted)
                        .fixedSize()
                        .position(x: center.x + cos(a) * (radius + 26),
                                  y: center.y + sin(a) * (radius + 18))
                }
            }
        }
        .frame(height: 240)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dimensions.map { "\($0.name) \(Int(($0.value * 100).rounded()))" }.joined(separator: ", ") + ", out of 100")
        .onAppear {
            if reduceMotion { drawn = 1 } else { withAnimation(.cwOut(0.9).delay(0.2)) { drawn = 1 } }
        }
    }

    static func angle(_ i: Int, _ n: Int) -> CGFloat {
        -.pi / 2 + 2 * .pi * CGFloat(i) / CGFloat(n)
    }
}

private struct RadarSpokes: Shape {
    let sides: Int
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 * 0.7
        var p = Path()
        for i in 0..<sides {
            let a = RadarChart.angle(i, sides)
            p.move(to: center)
            p.addLine(to: CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius))
        }
        return p
    }
}

private struct RadarPolygon: Shape {
    let sides: Int
    var scale: CGFloat = 1
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 * 0.7 * scale
        var p = Path()
        for i in 0..<sides {
            let a = RadarChart.angle(i, sides)
            let pt = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

private struct RadarDataPolygon: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let maxR = min(rect.width, rect.height) / 2 * 0.7
        var p = Path()
        for (i, v) in values.enumerated() {
            let a = RadarChart.angle(i, values.count)
            let r = maxR * CGFloat(v)
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}
