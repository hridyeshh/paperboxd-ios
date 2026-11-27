import Combine
import SwiftUI

/// This year's volumes for the profile's Wrapped card: the month being
/// written (fetched every time the profile appears) and the finished months
/// (fetched once and kept, because a finished month doesn't change).
@MainActor
final class WrappedShelfModel: ObservableObject {
    /// A finished month on the shelf.
    struct Volume: Codable, Equatable {
        let shelf: String
        let pages: Int
        let hasData: Bool
    }

    @Published private(set) var current: Wrapped?
    /// This year's months before the current one, by month number.
    @Published private(set) var past: [Int: Volume] = [:]

    /// Keyed by reader, so a shared phone never shows someone else's shelf.
    func load(username: String) async {
        let cal = Calendar.current, now = Date()
        let year = cal.component(.year, from: now), month = cal.component(.month, from: now)
        let tz = TimeZone.current.identifier
        let cacheKey = "pb_wrapped_volumes_\(username.lowercased())"
        var cache = UserDefaults.standard.data(forKey: cacheKey)
            .flatMap { try? JSONDecoder().decode([String: Volume].self, from: $0) } ?? [:]
        let keys = (1..<month).map { String(format: "%04d-%02d", year, $0) }

        async let fresh: Wrapped? = try? await APIClient.shared.request(
            path: Endpoints.wrapped(month: nil, timeZone: tz), requiresAuth: true)
        let missing = keys.filter { cache[$0] == nil }
        if !missing.isEmpty {
            // ponytail: one Wrapped call per missing month, at most eleven, once ever per month.
            // A small endpoint returning {month, top shelf, pages} would replace this.
            let fetched = await withTaskGroup(of: (String, Volume?).self) { group in
                for key in missing {
                    group.addTask {
                        let w: Wrapped? = try? await APIClient.shared.request(
                            path: Endpoints.wrapped(month: key, timeZone: tz), requiresAuth: true)
                        return (key, w.map { Volume(shelf: $0.genres.first?.name ?? "", pages: $0.totals.pages, hasData: $0.hasData) })
                    }
                }
                var out: [String: Volume] = [:]
                for await (key, v) in group { if let v { out[key] = v } }
                return out
            }
            cache.merge(fetched) { $1 }
            if let data = try? JSONEncoder().encode(cache) { UserDefaults.standard.set(data, forKey: cacheKey) }
        }
        past = Dictionary(uniqueKeysWithValues: (1..<month).compactMap { m in
            cache[String(format: "%04d-%02d", year, m)].map { (m, $0) }
        })
        if let w = await fresh { current = w }
    }
}

/// The way into Monthly Wrapped from your own profile (board W1): this year's
/// volumes as a shelf, each in its month's bright on the plain ink, and the
/// month being written as a dashed spine that fills as the month goes.
struct WrappedEntryCard: View {
    @ObservedObject var model: WrappedShelfModel
    let onOpen: () -> Void
    /// "YYYY-MM" of last month.
    let onOpenMonth: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filled = false

    private static let shorts = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    var body: some View {
        let cal = Calendar.current, now = Date()
        let year = cal.component(.year, from: now), month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)
        let days = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let prev = cal.date(byAdding: .month, value: -1, to: now) ?? now
        let prevKey = String(format: "%04d-%02d", cal.component(.year, from: prev), cal.component(.month, from: prev))
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Paperboxd Monthly")
                Spacer()
                Text(String(year))
            }
            .storyKicker()
            VStack(spacing: 0) {
                shelf(month: month, fraction: CGFloat(day) / CGFloat(days))
                Rectangle().frame(height: 3).padding(.horizontal, -6)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: "No. %02d · %@", month, now.formatted(.dateTime.month(.wide)))).storyKicker()
                Text("Still being written.").storyDisplay(32)
                Text(stats(left: days - day))
                    .font(.geist(15, relativeTo: .subheadline)).lineSpacing(5).opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button("Open your volume", action: onOpen)
                    .buttonStyle(StoryButtonStyle(ground: .ink))
                Button(prev.formatted(.dateTime.month(.wide))) { onOpenMonth(prevKey) }
                    .buttonStyle(StoryButtonStyle(ground: .ink, solid: false, fullWidth: false))
                    .accessibilityLabel("Open your \(prev.formatted(.dateTime.month(.wide))) Wrapped")
            }
        }
        .padding(18)
        .foregroundStyle(StoryGround.ink.fg)
        .background(StoryGround.ink.bg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private func stats(left: Int) -> String {
        let tail = "Every book you log goes into this volume."
        let days = left == 0 ? "last day" : "\(left) \(StoryMath.plural(left, "day")) to go"
        guard let w = model.current else { return tail }
        guard w.hasData else { return "Nothing logged yet, \(days). \(tail)" }
        return "\(w.totals.books) \(StoryMath.plural(w.totals.books, "book")) and \(w.totals.pages.formatted()) pages so far, \(days). \(tail)"
    }

    /// One spine per finished month (height is its pages), then this month's dashed volume.
    private func shelf(month: Int, fraction: CGFloat) -> some View {
        let paper = StoryGround.paper.bg
        let ink = StoryInk.forShelf(model.current?.genres.first?.name ?? "")
        let top = max(1, (model.past.values.map(\.pages) + [model.current?.totals.pages ?? 0]).max() ?? 1)
        return GeometryReader { g in
            let n = month - 1
            let spine = min(24, (g.size.width - 34 - CGFloat(n) * 3) / CGFloat(max(n, 1)))
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(1..<month, id: \.self) { m in
                    if let v = model.past[m], v.hasData {
                        let i = StoryInk.forShelf(v.shelf)
                        Spine(label: Self.shorts[m - 1], fill: i.bright, text: i.deep, width: spine,
                              height: 86 + 54 * CGFloat(v.pages) / CGFloat(top), font: .geist(10, .bold))
                    } else {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .strokeBorder(paper.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .frame(width: spine, height: 70)
                    }
                }
                ZStack(alignment: .bottom) {
                    Rectangle().fill(ink.bright)
                        .frame(height: 136 * fraction)
                        .scaleEffect(y: filled || reduceMotion ? 1 : 0.001, anchor: .bottom)
                    Text(Self.shorts[month - 1])
                        .font(.geist(10, .bold)).tracking(0.6).textCase(.uppercase)
                        .foregroundStyle(fraction > 0.55 ? ink.deep : paper)
                        .fixedSize()
                        .rotationEffect(.degrees(90))
                        .frame(maxHeight: .infinity)
                }
                .frame(width: 34, height: 136)
                .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(paper.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
        .frame(height: 150)
        .onAppear { withAnimation(.cwOut(1.2).delay(0.3)) { filled = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your \(Calendar.current.component(.year, from: Date())) shelf: \(model.past.values.filter(\.hasData).count) finished volumes and this month's, still being written")
    }
}

#if DEBUG
extension WrappedShelfModel {
    static func preview() -> WrappedShelfModel {
        let m = WrappedShelfModel()
        m.current = PreviewData.wrapped
        let shelves = ["History", "Literary Fiction", "Crime", "Contemporary", "Fantasy", "Self-help", "Mystery", "Fiction", "Romance", "Horror"]
        let pages = [1800, 1300, 2200, 1500, 2000, 1100, 2500, 2100, 1600, 1900]
        for m2 in 1..<Calendar.current.component(.month, from: Date()) where m2 <= shelves.count {
            m.past[m2] = Volume(shelf: shelves[m2 - 1], pages: pages[m2 - 1], hasData: m2 != 6)
        }
        return m
    }
}

#Preview("Wrapped — profile card") {
    WrappedEntryCard(model: .preview(), onOpen: {}, onOpenMonth: { _ in }).padding(20)
}
#endif
