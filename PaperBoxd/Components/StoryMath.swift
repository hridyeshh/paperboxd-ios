import Foundation

/// The arithmetic and copy rules behind the Stories (Wrapped + Fusion).
/// Foundation only, so scripts/selfcheck.sh can compile and check it.
enum StoryMath {
    /// djb2, because String.hashValue changes every launch.
    static func djb2(_ s: String) -> UInt32 {
        s.unicodeScalars.reduce(UInt32(5381)) { ($0 &<< 5) &+ $0 &+ $1.value }
    }

    /// 0 → "zero" … 12 → "twelve"; anything else in digits.
    static func spell(_ n: Int) -> String {
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        return words.indices.contains(n) ? words[n] : n.formatted()
    }

    /// "Nine", for the start of a sentence.
    static func Spell(_ n: Int) -> String {
        let s = spell(n)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        n == 1 ? one : (many ?? one + "s")
    }

    /// The month's number in its year (August → 8), from the backend's English name.
    static func issue(_ month: String) -> Int? {
        let names = ["january", "february", "march", "april", "may", "june", "july",
                     "august", "september", "october", "november", "december"]
        return names.firstIndex(of: month.lowercased()).map { $0 + 1 }
    }

    /// Days left in `month` of `year` after today, or nil when that month isn't the current one.
    static func daysLeft(month: Int, year: Int, now: Date = .now, calendar: Calendar = .current) -> Int? {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        guard c.year == year, c.month == month, let day = c.day,
              let range = calendar.range(of: .day, in: .month, for: now) else { return nil }
        return range.count - day
    }

    /// Fusion's duo name, by score band.
    static func duoName(_ score: Int) -> String {
        switch score {
        case 80...: "Bookends"
        case 60..<80: "Shelf mates"
        case 40..<60: "Friendly rivals"
        default: "Opposite shelves"
        }
    }

    /// The backend still writes the old casing in a few lines.
    static func brand(_ s: String) -> String {
        s.replacingOccurrences(of: "PaperBoxd", with: "Paperboxd")
    }

    // MARK: Shelf

    /// Spine widths for shelf shares: proportional to the share, none under `min`.
    static func shelfWidths(_ shares: [Int], total: Double, min: Double) -> [Double] {
        guard !shares.isEmpty else { return [] }
        var fixed = Set<Int>()
        var widths = [Double](repeating: min, count: shares.count)
        for _ in shares.indices {
            let free = shares.indices.filter { !fixed.contains($0) }
            let share = free.reduce(0.0) { $0 + Double(Swift.max(shares[$1], 0)) }
            let room = total - Double(fixed.count) * min
            var changed = false
            for i in free {
                let w = share > 0 ? room * Double(Swift.max(shares[i], 0)) / share : room / Double(free.count)
                widths[i] = w
                if w < min { fixed.insert(i); changed = true }
            }
            if !changed { break }
        }
        for i in fixed { widths[i] = min }
        return widths
    }

    /// The pop quiz's three spines: slot → genre index, the answer (0) at a
    /// place fixed by the month so it's stable but not always in the middle.
    static func quizSlots(seed: String) -> [Int] {
        var rest = djb2(seed + "·") % 2 == 0 ? [1, 2] : [2, 1]
        rest.insert(0, at: Int(djb2(seed) % 3))
        return rest
    }

    /// Which of the rank curve's 24 bars is "you" for a top-N% percentile.
    static func rankBar(_ percentile: Int) -> Int {
        Swift.min(23, Swift.max(0, Int(((1 - Double(percentile) / 100) * 23).rounded())))
    }

    /// "921 of your 2,847 pages. A third of your month."
    static func shareOfMonth(_ part: Int, of whole: Int) -> String {
        guard whole > 0 else { return "" }
        let f = Double(part) / Double(whole)
        switch f {
        case 0.95...: return "Nearly all of your month."
        case 0.6...: return "Most of your month."
        case 0.45...: return "Half your month."
        case 0.3...: return "A third of your month."
        case 0.22...: return "A quarter of your month."
        case 0.15...: return "A fifth of your month."
        default: return "\(Int((f * 100).rounded()))% of your month."
        }
    }

    // MARK: The pile

    /// The month's pages as copies of one well-known book.
    struct Pile: Equatable {
        let title: String
        let pages: Int
        let copies: Int
        let remainder: Int
    }

    static let pileBooks: [(title: String, pages: Int)] = [("War and Peace", 1225), ("The Hobbit", 310), ("The Great Gatsby", 180)]

    static func pile(_ pages: Int) -> Pile {
        let ref = pileBooks.first { pages >= $0.pages } ?? pileBooks[pileBooks.count - 1]
        return Pile(title: ref.title, pages: ref.pages, copies: pages / ref.pages, remainder: pages % ref.pages)
    }

    /// "That's War and Peace twice, with 397 pages to spare."
    static func pileLine(_ p: Pile) -> String {
        if p.copies == 0 {
            let f = Double(p.remainder) / Double(p.pages)
            let part = f >= 0.75 ? "most of" : f >= 0.45 ? "half of" : f >= 0.25 ? "a quarter of" : "the first pages of"
            return "That's \(part) \(p.title)."
        }
        let spare = "\(p.remainder.formatted()) \(plural(p.remainder, "page")) to spare"
        if p.remainder == 0 {
            return "That's \(p.title) \(times(p.copies)), exactly."
        }
        if p.copies == 1 { return "That's all of \(p.title), with \(spare)." }
        return "That's \(p.title) \(times(p.copies)), with \(spare)."
    }

    private static func times(_ n: Int) -> String {
        n == 1 ? "once" : n == 2 ? "twice" : "\(spell(n)) times"
    }
}
