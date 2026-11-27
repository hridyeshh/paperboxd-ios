import SwiftUI

/// The reading heatmap (AppProfile 06): pages a day in five ink steps, with
/// the year tabs, month labels, pages, days read and longest streak, laid
/// straight on paper. Data comes from GET /reading/activity (`ReadingActivity`).
struct ReadingHeatmapView: View {
    let activity: ReadingActivity
    let selectedYear: Int
    let onSelectYear: (Int) -> Void

    // Cell geometry
    private let cell: CGFloat = 9
    private let gap: CGFloat = 3

    /// Empty → most: surface-2, then ink at four strengths.
    private static let ramp: [Color] = [
        .surface2, .ink.opacity(0.22), .ink.opacity(0.45), .ink.opacity(0.7), .ink,
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Reading activity").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    ForEach(yearTabs, id: \.self) { yr in
                        let active = yr == selectedYear
                        Button { onSelectYear(yr) } label: {
                            Text(String(yr))
                                .font(.geistMono(11, active ? .semibold : .regular, relativeTo: .caption2))
                                .foregroundStyle(active ? Color.ink : Color.muted)
                                .padding(.horizontal, 6)
                                .frame(minHeight: 28)
                                .background { if active { Capsule().fill(Color.surface2) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    grid
                    monthHeader
                }
            }
            // The server caps the current year at today, so the grid's trailing
            // edge is the current week — land there instead of on January.
            .defaultScrollAnchor(.trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Self.grouped(activity.totalPages)) pages over \(activity.daysRead) days in \(String(selectedYear))")

            HStack {
                Text("\(Self.grouped(activity.totalPages)) pages")
                Spacer(minLength: 8)
                Text("\(activity.daysRead) days · \(activity.longestStreak)-day streak")
            }
            .cw(.label)
            .foregroundStyle(Color.muted)
        }
    }

    /// The three most recent years up to the current one, ascending.
    private var yearTabs: [Int] {
        let now = Calendar(identifier: .gregorian).component(.year, from: Date())
        return [now - 2, now - 1, now]
    }

    // MARK: - Month labels (under the grid, as the board)

    private var monthHeader: some View {
        HStack(spacing: gap) {
            ForEach(Array(monthMarkers.enumerated()), id: \.offset) { _, label in
                Text(label)
                    .font(.geistMono(9, .medium))
                    .foregroundStyle(Color.muted)
                    .fixedSize()
                    .frame(width: cell, alignment: .leading)
            }
        }
        .frame(height: 12, alignment: .leading)
    }

    // MARK: - Grid

    private var grid: some View {
        HStack(spacing: gap) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, col in
                VStack(spacing: gap) {
                    ForEach(Array(col.enumerated()), id: \.offset) { _, lvl in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(lvl.map { Self.ramp[$0] } ?? Color.clear)
                            .frame(width: cell, height: cell)
                    }
                }
            }
        }
    }

    // MARK: - Grid model

    /// Week columns of 7 day-levels (Sun→Sat). `nil` = a padding cell outside the
    /// year (before Jan 1 / after the last real day) — rendered transparent.
    private var columns: [[Int?]] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let startDate = Self.parse(activity.start),
              let endDate = Self.parse(activity.end) else { return [] }

        var pagesByKey: [String: Int] = [:]
        for d in activity.days { pagesByKey[d.date] = d.pages }

        let startWeekday = cal.component(.weekday, from: startDate) // 1 = Sunday
        let gridStart = cal.date(byAdding: .day, value: -(startWeekday - 1), to: startDate)!
        let endWeekday = cal.component(.weekday, from: endDate)
        let gridEnd = cal.date(byAdding: .day, value: 7 - endWeekday, to: endDate)!

        var cols: [[Int?]] = []
        var cur = gridStart
        while cur <= gridEnd {
            var col: [Int?] = []
            for _ in 0..<7 {
                if cur >= startDate && cur <= endDate {
                    col.append(Self.level(pagesByKey[Self.key(cur)] ?? 0))
                } else {
                    col.append(nil)
                }
                cur = cal.date(byAdding: .day, value: 1, to: cur)!
            }
            cols.append(col)
        }
        return cols
    }

    /// One entry per column: the 3-letter month label at the column where a new
    /// month first appears, empty otherwise.
    private var monthMarkers: [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let startDate = Self.parse(activity.start),
              let endDate = Self.parse(activity.end) else { return [] }

        let months = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
        let startWeekday = cal.component(.weekday, from: startDate)
        let gridStart = cal.date(byAdding: .day, value: -(startWeekday - 1), to: startDate)!
        // Walk the same padded range as `columns` so the header always has
        // exactly one marker per week column.
        let endWeekday = cal.component(.weekday, from: endDate)
        let gridEnd = cal.date(byAdding: .day, value: 7 - endWeekday, to: endDate)!

        var markers: [String] = []
        var cur = gridStart
        var lastMonth = -1
        while cur <= gridEnd {
            // month of the first in-year day of this column
            var repMonth = -1
            var probe = cur
            for _ in 0..<7 {
                if probe >= startDate && probe <= endDate {
                    repMonth = cal.component(.month, from: probe) - 1
                    break
                }
                probe = cal.date(byAdding: .day, value: 1, to: probe)!
            }
            if repMonth >= 0 && repMonth != lastMonth {
                markers.append(months[repMonth])
                lastMonth = repMonth
            } else {
                markers.append("")
            }
            cur = cal.date(byAdding: .day, value: 7, to: cur)!
        }
        return markers
    }

    // MARK: - Helpers

    private static func level(_ pages: Int) -> Int {
        switch pages {
        case ..<1:   return 0
        case ...12:  return 1
        case ...30:  return 2
        case ...55:  return 3
        default:     return 4
        }
    }

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func parse(_ s: String) -> Date? { parser.date(from: s) }
    private static func key(_ d: Date) -> String { parser.string(from: d) }

    private static func grouped(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}
