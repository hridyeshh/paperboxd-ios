import SwiftUI

/// Scan & Know flow coordinator. Presented full screen from Ask Jazy's scan button.
///
/// Stages: Scan → Analyzing (the breakout game fills the wait while the backend scores
/// the scanned ISBN) → Reveal (count-up) → Breakdown. The book + score + breakdown are
/// real — fetched from `POST /api/v1/scan/analyze`, not hardcoded.
struct ScanFlowView: View {
    @Environment(\.dismiss) private var dismiss

    enum Stage { case scan, analyzing, reveal, breakdown }
    @State private var stage: Stage = .scan
    @State private var isbn = ""
    @State private var pendingTitle: String?
    @State private var result: ScanResult?
    @State private var loadError: String?
    /// The scan endpoint's only 403 is `scans_exhausted`; drives the exhausted layout.
    @State private var loadErrorExhausted = false

    var body: some View {
        ZStack {
            ground.ignoresSafeArea()

            switch stage {
            case .scan:
                ScanScreen(onScanIt: { startScan($0, title: $1) }, onClose: { dismiss() })
                    .transition(.opacity)
            case .analyzing:
                AnalyzingScreen(book: result, pendingTitle: pendingTitle, error: loadError,
                                exhausted: loadErrorExhausted,
                                onReveal: { go(.reveal) },
                                onRetry: { startScan(isbn, title: pendingTitle) },
                                onBack: { go(.scan) },
                                onClose: { dismiss() })
                    .transition(.opacity)
            case .reveal:
                if let result {
                    RevealScreen(result: result,
                                 onBreakdown: { go(.breakdown) }, onClose: { dismiss() })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            case .breakdown:
                if let result {
                    BreakdownScreen(result: result, onClose: { dismiss() })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        // The camera is always night. Inside this full-screen cover the
        // preference scopes to the presentation (and sets a light status bar);
        // Analyzing onwards follows the app, which is light until Phase 10.
        .preferredColorScheme(stage == .scan ? .dark : .light)
    }

    private var ground: Color {
        switch stage {
        case .scan: Color(rgb: 0x0B0B0A)
        case .analyzing: Color.paper
        case .reveal, .breakdown: Color.surface
        }
    }

    private func startScan(_ code: String, title: String?) {
        isbn = code
        pendingTitle = title
        result = nil
        loadError = nil
        loadErrorExhausted = false
        go(.analyzing)
        // scan_succeeded / scan_failed are emitted server-side; only the start
        // is visible from here, and it is what makes the drop-off measurable.
        Analytics.track("scan_started", metadata: ["isbn": code])
        Task {
            do {
                let r = try await ScanService.analyze(isbn: code)
                await MainActor.run { withAnimation { result = r } }
            } catch {
                await MainActor.run {
                    loadError = friendlyMessage(error)
                    // The scan endpoint returns 403 only when free scans are used up.
                    if case .forbidden = error as? APIError { loadErrorExhausted = true }
                }
            }
        }
    }

    private func friendlyMessage(_ error: Error) -> String {
        if case .decoding = error as? APIError { return "Couldn't read the score. Try again." }
        if case .transport = error as? APIError { return "No internet connection" }
        return (error as? APIError)?.errorDescription ?? "Something went wrong. Try again."
    }

    private func go(_ next: Stage) {
        withAnimation(.easeInOut(duration: 0.45)) { stage = next }
    }
}

#Preview {
    ScanFlowView()
}
