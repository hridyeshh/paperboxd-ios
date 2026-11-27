import SwiftUI

/// 01 — Scan (AppScanCamera). Always night: the flow sets the dark scheme for
/// this stage, so the tokens resolve to their night values. Glass controls,
/// night glass cards, a paper sweep line. The brackets lock onto a read code
/// while its title is looked up, then the card names the book.
struct ScanScreen: View {
    /// (isbn, resolved title if known) → start analysis.
    let onScanIt: (String, String?) -> Void
    let onClose: () -> Void

    private enum FallbackKind { case denied, unavailable, offline }

    @ObservedObject private var net = NetworkMonitor.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scannedISBN: String?
    @State private var status: BarcodeScannerView.Status = .scanning
    @State private var torchOn = false
    @State private var found: ScanSearchHit?
    @State private var titleLoading = false
    @State private var showManual = false

    private var cameraLive: Bool { net.isOnline && status == .scanning }
    private var locked: Bool { scannedISBN != nil }
    /// Framing, then locked on while the title is looked up; gone once it's back.
    private var showBrackets: Bool { cameraLive && (!locked || titleLoading) }

    var body: some View {
        ZStack {
            Color(rgb: 0x0B0B0A).ignoresSafeArea()

            // Offline: never start the camera — the analyze call would fail anyway.
            if net.isOnline {
                BarcodeScannerView(onCode: handleCode, onStatus: { status = $0 }, torchOn: torchOn)
                    .ignoresSafeArea()
            }

            if cameraLive { washes }
            if showBrackets { viewfinder.transition(.opacity) }

            VStack(spacing: 0) {
                topBar
                Spacer()
                VStack(spacing: 12) {
                    if !net.isOnline {
                        fallbackCard(.offline)
                    } else if let isbn = scannedISBN {
                        isbnCard(isbn)
                            .transition(reduceMotion ? .opacity : .offset(y: 28).combined(with: .opacity))
                    } else if status == .denied {
                        fallbackCard(.denied)
                    } else if status == .unavailable {
                        fallbackCard(.unavailable)
                    }
                    typeTitle
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
        }
        .animation(.cwOut(CW.d3), value: net.isOnline)
        .sensoryFeedback(.impact(weight: .light), trigger: torchOn)
        .sensoryFeedback(.impact(weight: .light), trigger: locked)
        .sheet(isPresented: $showManual) {
            ManualSearchSheet { isbn, title in
                showManual = false
                onScanIt(isbn, title)
            }
        }
    }

    private func handleCode(_ code: String) {
        guard scannedISBN == nil else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .cwOut(CW.d4)) {
            scannedISBN = code
            titleLoading = true
        }
        Task {
            let hit = await ScanService.lookupBook(isbn: code)
            await MainActor.run {
                withAnimation(.cwOut(CW.d3)) { found = hit; titleLoading = false }
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        ZStack {
            Text("Scan & Know")
                .font(.geist(17, .semibold, relativeTo: .headline))
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                glassButton("xmark", label: "Close", action: onClose)
                Spacer()
                glassButton(torchOn ? "bolt" : "bolt.slash", label: "Torch") { torchOn.toggle() }
                    .accessibilityValue(torchOn ? "On" : "Off")
            }
        }
        .frame(height: 56)
        .padding(.horizontal, 16)
    }

    private func glassButton(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .cwGlassCircle()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Feed washes, brackets, sweep

    private var washes: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.72), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 170)
            Spacer()
            LinearGradient(colors: [.clear, .black.opacity(0.86)], startPoint: .top, endPoint: .bottom)
                .frame(height: 300)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var viewfinder: some View {
        ZStack {
            FramingBrackets()
                .stroke(Color.ink, lineWidth: 3)
                .frame(width: locked ? 184 : 260, height: locked ? 118 : 180)
                .animation(reduceMotion ? nil : .cwSpring, value: locked)
            if !locked {
                SweepLine().frame(width: 254, height: 2)
                Text("Line up the barcode on the back cover")
                    .font(.geistMono(11, .medium, relativeTo: .caption2))
                    .tracking(0.66)
                    .foregroundStyle(Color.ink.opacity(0.84))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, CW.gutter)
                    .offset(y: 123)
                    .onAppear {
                        AccessibilityNotification.Announcement("Line up the barcode on the back cover").post()
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - Cards

    private func isbnCard(_ isbn: String) -> some View {
        HStack(spacing: 12) {
            if let found {
                BookCoverView(url: found.coverURL, width: 40, cornerRadius: 0,
                              title: found.title, author: found.author)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "barcode")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.muted)
                    .frame(width: 40, height: 56)
                    .background(Color.surface2, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(found == nil ? "ISBN found" : "Book found").cw(.label).foregroundStyle(Color.muted)
                if let found {
                    Text(found.title)
                        .font(.geist(16, .semibold, relativeTo: .headline))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    isbnLine(isbn)
                } else if titleLoading {
                    HStack(spacing: 8) {
                        PBSpinner(tint: Color.ink2, size: 13)
                        Text("Finding the book…").cw(.footnote).foregroundStyle(Color.ink2)
                    }
                    isbnLine(isbn)
                } else {
                    Text(isbn)
                        .font(.geistMono(15, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Text("Couldn't find the title — scan anyway")
                        .cw(.footnote)
                        .foregroundStyle(Color.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { onScanIt(isbn, found?.title) } label: {
                HStack(spacing: 6) {
                    Text("Scan it")
                    Image(systemName: "arrow.right").font(.system(size: 13, weight: .semibold))
                }
            }
            .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
        }
        .padding(12)
        .nightGlass(22)
    }

    private func isbnLine(_ isbn: String) -> some View {
        Text(isbn)
            .font(.geistMono(12, relativeTo: .caption))
            .foregroundStyle(Color.muted)
            .lineLimit(1)
    }

    private func fallbackCard(_ kind: FallbackKind) -> some View {
        VStack(spacing: 8) {
            Image(systemName: fallbackIcon(kind))
                .font(.system(size: 22))
                .foregroundStyle(Color.ink)
                .accessibilityHidden(true)
            Text(fallbackTitle(kind))
                .font(.geist(17, .semibold, relativeTo: .headline))
                .foregroundStyle(Color.ink)
            Text(fallbackBody(kind))
                .font(.geist(14, relativeTo: .subheadline))
                .foregroundStyle(Color.ink2)
            if kind == .denied {
                Button("Open Settings", action: openSettings)
                    .buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                    .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .nightGlass(26)
        .transition(.opacity)
    }

    private func fallbackIcon(_ kind: FallbackKind) -> String {
        switch kind {
        case .denied:      return "lock"
        case .unavailable: return "camera"
        case .offline:     return "wifi.slash"
        }
    }

    private func fallbackTitle(_ kind: FallbackKind) -> String {
        switch kind {
        case .denied:      return "Camera access needed"
        case .unavailable: return "Camera unavailable"
        case .offline:     return "No internet connection"
        }
    }

    private func fallbackBody(_ kind: FallbackKind) -> String {
        switch kind {
        case .denied:      return "Enable camera access to scan a book's barcode."
        case .unavailable: return "This device has no camera — try on your phone."
        case .offline:     return "Scanning needs a connection to score your book. Reconnect and try again."
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private var typeTitle: some View {
        Button { showManual = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                Text("Type the title instead")
            }
            .font(.geist(14, .medium, relativeTo: .subheadline))
            .foregroundStyle(Color.ink.opacity(0.8))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pieces

/// The paper line that sweeps the frame, 1.6 s each way; centred and still
/// under reduced motion. Its own view so the loop starts whenever it appears.
private struct SweepLine: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var down = false

    var body: some View {
        LinearGradient(colors: [.clear, Color.ink, .clear], startPoint: .leading, endPoint: .trailing)
            .clipShape(Capsule())
            .offset(y: reduceMotion ? 0 : (down ? 84 : -84))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.cwInOut(1.6).repeatForever(autoreverses: true)) { down = true }
            }
    }
}

private extension View {
    /// The camera's night glass card: surface at 88% over a blur, a 0.5 pt
    /// hairline and a deep shadow, so the screen stays dark.
    func nightGlass(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(Color.surface.opacity(0.88), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Color.line2, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.7), radius: 20, y: 18)
    }
}

/// Four corner brackets, 28 pt arms with 7 pt rounded corners.
struct FramingBrackets: Shape {
    func path(in rect: CGRect) -> Path {
        let c: CGFloat = 28, r: CGFloat = 7
        let corners: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: rect.minX, y: rect.minY + c), CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX + c, y: rect.minY)),
            (CGPoint(x: rect.maxX - c, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + c)),
            (CGPoint(x: rect.maxX, y: rect.maxY - c), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.maxX - c, y: rect.maxY)),
            (CGPoint(x: rect.minX + c, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY - c)),
        ]
        var p = Path()
        for (start, corner, end) in corners {
            p.move(to: start)
            p.addArc(tangent1End: corner, tangent2End: end, radius: r)
            p.addLine(to: end)
        }
        return p
    }
}
