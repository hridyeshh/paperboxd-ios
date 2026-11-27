import SwiftUI
import Combine

/// Scan & Know's small shared pieces. Colours come from the Cover Wall tokens;
/// the covers are the only colour.

// ponytail: alias until Phase 10 deletes it. Only SmartTBRView still reads SK.
enum SK {
    static let bg       = Color.paper
    static let bgSoft   = Color.paper
    static let bgSofter = Color.surface
    static let panel    = Color.surface
    static let ink      = Color.ink
    static let sub      = Color.muted
    static let faint    = Color.muted
    static let line     = Color.ink
    static let accent   = Color.ink
    static let border   = Color.line
    static let track    = Color.line
    static let coverGradient = LinearGradient(colors: [Color.surface2, Color.surface3],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - Mono label (SmartTBRView only, until Phase 10)

struct MonoLabel: View {
    let text: String
    var size: CGFloat = 10
    var tracking: CGFloat = 1.8
    var color: Color = .muted
    var weight: Font.Weight = .regular
    var body: some View {
        Text(text.uppercased())
            .font(.geistMono(size, weight))
            .tracking(tracking)
            .foregroundStyle(color)
    }
}

// MARK: - Live dot

/// The ink dot that pulses while something is working (1.2 s); still under
/// reduced motion.
struct LiveDot: View {
    var size: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(Color.ink)
            .frame(width: size, height: size)
            .opacity(dim ? 0.25 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.cwInOut(0.6).repeatForever(autoreverses: true)) { dim = true }
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Numbers

/// Rolls random digits while a count is still on its way, so the cell reads as
/// tallying rather than blank. The parent swaps in CountUpText when it lands.
struct RollingNumber: View {
    var font: Font = .geistMono(21, .semibold)
    var color: Color = .muted
    var digits: Int = 3

    @State private var value = 0
    private let timer = Timer.publish(every: 0.09, on: .main, in: .common).autoconnect()

    var body: some View {
        Text(value.formatted(.number))
            .font(font)
            .foregroundStyle(color)
            .monospacedDigit()
            .onReceive(timer) { _ in
                let lo = Int(pow(10.0, Double(digits - 1))), hi = Int(pow(10.0, Double(digits)))
                value = Int.random(in: lo..<hi)
            }
    }
}

/// Eases 0 → `target` over `duration` (ease-out cubic), monospaced digits.
/// `duration: 0` shows the target at once (reduced motion).
struct CountUpText: View {
    let target: Int
    var duration: Double = 1.0
    var font: Font = .geistMono(21, .semibold)
    var color: Color = .ink
    var grouping: Bool = true

    @State private var value = 0

    var body: some View {
        Text(grouping ? value.formatted(.number) : "\(value)")
            .font(font)
            .foregroundStyle(color)
            .monospacedDigit()
            .onAppear(perform: run)
    }

    private func run() {
        guard target > 0, duration > 0 else { value = target; return }
        let steps = min(target, 60)
        for s in 1...steps {
            let p = Double(s) / Double(steps)
            let eased = 1 - pow(1 - p, 3)
            DispatchQueue.main.asyncAfter(deadline: .now() + duration * p) {
                value = s == steps ? target : Int(eased * Double(target))
            }
        }
    }
}
