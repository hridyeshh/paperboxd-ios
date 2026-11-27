import SwiftUI

/// AppBook 02 `bp-prog`: page and total in mono, round ± (hold for ±10), a
/// bar, and the honest finish estimate. ± saves after a short pause; tapping
/// the page number opens the Log pages sheet.
struct PageProgressView: View {
    let progress: ReadingProgress?
    let bookPageCount: Int?
    let onUpdate: (Int, Int) async -> Void
    let onOpenLog: () -> Void

    @State private var page = 0
    @State private var saved = 0

    private var total: Int { progress?.totalPages ?? bookPageCount ?? 0 }
    private var percent: Double { total > 0 ? min(Double(page) / Double(total), 1) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Reading progress").cw(.label).foregroundStyle(Color.muted)
                Spacer()
                if total > 0 {
                    Text("\(Int((percent * 100).rounded()))%")
                        .font(.geistMono(13, relativeTo: .footnote)).monospacedDigit()
                        .foregroundStyle(Color.ink)
                }
            }
            HStack(alignment: .center) {
                Button(action: onOpenLog) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(page)")
                            .font(.geistMono(34, .semibold, relativeTo: .largeTitle))
                            .tracking(-1.36)
                            .contentTransition(.numericText(value: Double(page)))
                        Text(total > 0 ? "/ \(total)" : "/ set total")
                            .font(.geistMono(15, .medium, relativeTo: .callout))
                            .foregroundStyle(Color.muted)
                    }
                    .foregroundStyle(Color.ink)
                    .monospacedDigit()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(total > 0 ? "Page \(page) of \(total)" : "Page \(page)")
                .accessibilityHint("Opens Log pages")
                Spacer()
                HStack(spacing: 8) {
                    PageStepButton(delta: -1, label: "One page back", step: step)
                    PageStepButton(delta: 1, label: "One page forward", step: step)
                }
            }
            if total > 0 {
                Capsule().fill(Color.surface3)
                    .frame(height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule().fill(Color.ink).frame(width: g.size.width * percent)
                        }
                    }
                    .animation(.cwOut(CW.d2), value: percent)
                    .accessibilityHidden(true)
            }
            if let line = Self.finishLine(progress?.estimatedFinishDate) {
                Text(line).cw(.footnote).foregroundStyle(Color.muted)
            }
        }
        .padding(16)
        .bookCard()
        .onAppear(perform: sync)
        .onChange(of: progress?.currentPage) { sync() }
        // ponytail: saves 0.9 s after the last ± tap, so a run of taps is one log.
        .task(id: page) {
            guard page != saved else { return }
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            saved = page
            await onUpdate(page, total)
        }
    }

    private func step(_ delta: Int) {
        page = max(0, min(page + delta, total > 0 ? total : Int.max))
    }

    private func sync() {
        page = progress?.currentPage ?? 0
        saved = page
    }

    /// "At this pace, finished by Tuesday" within a week, a date after; nil
    /// when the server has no pace yet.
    static func finishLine(_ date: String?) -> String? {
        guard let date, date.count >= 10 else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: String(date.prefix(10))) else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: d).day ?? 0
        if days < 0 { return nil }
        let when = days < 7 ? d.formatted(.dateTime.weekday(.wide)) : d.formatted(.dateTime.day().month(.abbreviated))
        return "At this pace, finished by \(when)"
    }
}

/// A round ± that logs one page per tap and repeats by ten while held, with a
/// light tick per step.
struct PageStepButton: View {
    let delta: Int
    let label: String
    let step: (Int) -> Void
    var size: CGFloat = 44
    var fill: Color = .surface2

    @State private var repeater: Task<Void, Never>?
    @State private var ticks = 0

    var body: some View {
        Image(systemName: delta < 0 ? "minus" : "plus")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Color.ink)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .contentShape(Circle())
            .onTapGesture { step(delta) }
            .onLongPressGesture(minimumDuration: 0.4, perform: {}, onPressingChanged: { pressing in
                repeater?.cancel()
                guard pressing else { return }
                repeater = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(0.4))
                    while !Task.isCancelled {
                        step(delta * 10)
                        ticks += 1
                        try? await Task.sleep(for: .seconds(0.35))
                    }
                }
            })
            .sensoryFeedback(.impact(weight: .light), trigger: ticks)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { step(delta) }
            .accessibilityAction(named: delta < 0 ? "Back 10 pages" : "Forward 10 pages") { step(delta * 10) }
            .onDisappear { repeater?.cancel() }
    }
}
