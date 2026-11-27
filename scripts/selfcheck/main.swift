import Foundation

// Values computed from the web code (cover.tsx / use-cover-tint.ts).
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("FAIL:", what); failures += 1 }
}

let fallback: [(String, UInt32)] = [
    ("Piranesi", 0x7A5A3A), ("Klara and the Sun", 0x6B3A3A), ("Circe", 0x3A3A52),
    ("Never Let Me Go", 0x3E5641), ("", 0x4A3B5C),
]
for (title, want) in fallback {
    let got = CoverMath.fallbackHex[CoverMath.fallbackIndex(title)]
    check(got == want, "fallback \"\(title)\" = \(String(format: "%06X", got)), want \(String(format: "%06X", want))")
}

let tones: [(UInt32, CoverMath.TextTone)] = [
    (0xF45D50, .ink), (0x3B2A1D, .paper), (0xE8D5B7, .ink), (0x777777, .ink), (0x2E4D38, .paper),
]
for (hex, want) in tones {
    check(CoverMath.textOn(hex: hex) == want, "textOn \(String(format: "%06X", hex)) want \(want)")
}

// A red pixel outweighs a white one: weights 1.15 and 0.15.
let avg = CoverMath.weightedAverage(rgba: [255, 0, 0, 255, 255, 255, 255, 255])
check(avg == (255, 29, 29), "weightedAverage = \(avg), want (255, 29, 29)")

// Ask Jazy's shelf matches the board script (AppJazyPull, seeds 20260905 and 77).
let near = CoverMath.spines(count: 26, widths: 14...36, heights: 150...220, flagEvery: 5, seed: 20260905)
let far = CoverMath.spines(count: 30, widths: 10...22, heights: 92...138, flagEvery: nil, seed: 77)
check(Array(near.prefix(3)) == [.init(width: 23, height: 195, colour: 0, flagged: false),
                                .init(width: 16, height: 202, colour: 1, flagged: true),
                                .init(width: 34, height: 183, colour: 2, flagged: false)], "near spines \(near.prefix(3))")
check(near.reduce(0) { $0 + $1.width } == 597 && far.reduce(0) { $0 + $1.width } == 492, "shelf widths")
check(far.prefix(3).map(\.height) == [104, 116, 101] && !far.contains(where: \.flagged), "far spines")

// The backend's username rule: 3–50 of a–z, 0–9, _ or -, nothing else.
for name in ["maya_reads", "a-b", "abc", String(repeating: "x", count: 50)] {
    check(Username.isValid(name), "username \"\(name)\" should pass")
}
for name in ["", "ab", String(repeating: "x", count: 51), "Maya", "maya reads", "maya\n", "mayä", "maya.reads"] {
    check(!Username.isValid(name), "username \"\(name)\" should fail")
}

// Edit profile's cropper: a tall photo under a square mask, a wide one under 3:1.
let tall = CGSize(width: 1000, height: 2000), square = CGSize(width: 300, height: 300)
check(CropMath.sourceRect(image: tall, mask: square, zoom: 1, offset: .zero) == CGRect(x: 0, y: 500, width: 1000, height: 1000),
      "crop centred at zoom 1")
check(CropMath.sourceRect(image: tall, mask: square, zoom: 1, offset: CGSize(width: 0, height: 9999)) == CGRect(x: 0, y: 0, width: 1000, height: 1000),
      "crop dragged down stops at the top edge")
check(CropMath.sourceRect(image: tall, mask: square, zoom: 2, offset: .zero) == CGRect(x: 250, y: 750, width: 500, height: 500),
      "crop centred at zoom 2")
check(CropMath.sourceRect(image: CGSize(width: 3000, height: 2000), mask: CGSize(width: 372, height: 124), zoom: 1, offset: .zero)
      == CGRect(x: 0, y: 500, width: 3000, height: 1000), "banner crop is 3:1 across the full width")

// Stories: the pile, the shelf, the quiz and the duo names (boards W3, W5, W4, F6).
check(StoryMath.pileLine(StoryMath.pile(2847)) == "That's War and Peace twice, with 397 pages to spare.", "pile 2847")
check(StoryMath.pileLine(StoryMath.pile(1322)) == "That's all of War and Peace, with 97 pages to spare.", "pile 1322")
check(StoryMath.pileLine(StoryMath.pile(620)) == "That's The Hobbit twice, exactly.", "pile 620")
check(StoryMath.pileLine(StoryMath.pile(100)) == "That's half of The Great Gatsby.", "pile 100")
let shelf = StoryMath.shelfWidths([41, 28, 17, 9, 5], total: 338, min: 29).map { Int($0.rounded()) }
check(shelf == [133, 91, 55, 29, 29], "shelf widths \(shelf)")
check(StoryMath.duoName(80) == "Bookends" && StoryMath.duoName(69) == "Shelf mates"
      && StoryMath.duoName(40) == "Friendly rivals" && StoryMath.duoName(39) == "Opposite shelves", "duo names")
let slots = StoryMath.quizSlots(seed: "August2026")
check(Set(slots) == [0, 1, 2] && slots.count == 3, "quiz slots \(slots)")
check(StoryMath.rankBar(3) == 22 && StoryMath.rankBar(100) == 0, "rank bar")
check(StoryMath.shareOfMonth(921, of: 2847) == "A third of your month.", "share of month")
check(StoryMath.issue("August") == 8 && StoryMath.issue("Smarch") == nil, "issue number")
var nov25 = DateComponents(); nov25.year = 2026; nov25.month = 11; nov25.day = 25; nov25.hour = 12
let cal = Calendar(identifier: .gregorian)
check(StoryMath.daysLeft(month: 11, year: 2026, now: cal.date(from: nov25)!, calendar: cal) == 5, "days left in November")
check(StoryMath.daysLeft(month: 10, year: 2026, now: cal.date(from: nov25)!, calendar: cal) == nil, "October is closed")

// The finish moment's month strip.
func noon(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
let inNov = FinishSpan(start: noon(2026, 11, 3), finish: noon(2026, 11, 28), calendar: cal)
check(inNov.daysInMonth == 30 && inNov.firstDay == 3 && inNov.finishDay == 28 && inNov.days == 25, "finish span inside November")
let fromOct = FinishSpan(start: noon(2026, 10, 3), finish: noon(2026, 11, 28), calendar: cal)
check(fromOct.firstDay == 1 && fromOct.days == 56, "finish span started in October")
let sameDay = FinishSpan(start: noon(2026, 2, 9), finish: noon(2026, 2, 9), calendar: cal)
check(sameDay.daysInMonth == 28 && sameDay.firstDay == 9 && sameDay.days == 1, "finish span on one February day")
let noStart = FinishSpan(start: nil, finish: noon(2026, 11, 28), calendar: cal)
check(noStart.firstDay == 28 && noStart.days == nil, "finish span without a start")
let badStart = FinishSpan(start: noon(2026, 12, 1), finish: noon(2026, 11, 28), calendar: cal)
check(badStart.firstDay == 28 && badStart.days == nil, "finish span with a start after the finish")
check(FinishSpan(start: noon(2025, 11, 20), finish: noon(2026, 11, 28), calendar: cal).firstDay == 1, "finish span a year back, same month")

print(failures == 0 ? "selfcheck: ok" : "selfcheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
