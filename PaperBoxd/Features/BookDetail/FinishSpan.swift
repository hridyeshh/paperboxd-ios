import Foundation

/// The finish moment's month strip (board "A diary entry", 2026-11-28): the
/// finish day's month as one tick a day, the days you were reading the book
/// raised, the finish day last. Foundation only, so scripts/selfcheck.sh checks it.
struct FinishSpan {
    let daysInMonth: Int
    let finishDay: Int
    /// The first raised day: the start day if you began this month, 1 if you
    /// began earlier, the finish day itself when there's no start date.
    let firstDay: Int
    /// Calendar days from start to finish, at least 1; nil without a start.
    let days: Int?

    init(start: Date?, finish: Date, calendar cal: Calendar = .current) {
        let f = cal.startOfDay(for: finish)
        daysInMonth = cal.range(of: .day, in: .month, for: f)?.count ?? 30
        finishDay = cal.component(.day, from: f)
        // A start after the finish is bad data: shown as no start.
        guard let start, let diff = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: f).day, diff >= 0 else {
            firstDay = finishDay
            days = nil
            return
        }
        days = max(1, diff)
        firstDay = cal.isDate(start, equalTo: f, toGranularity: .month) ? cal.component(.day, from: start) : 1
    }
}
