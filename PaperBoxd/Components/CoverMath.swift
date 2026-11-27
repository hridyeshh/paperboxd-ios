import Foundation

/// Cover colour maths, kept identical to the web so a book tints the same on
/// both: `fallbackColour` in components/ui/shared/cover.tsx, `textOn` and
/// `sampleCover` in components/ui/book/use-cover-tint.ts.
/// Foundation-only so scripts/selfcheck.sh can compile it without the app.
enum CoverMath {
    /// Typeset fallback palette, in the web's order.
    static let fallbackHex: [UInt32] = [0x4A3B5C, 0x3E5641, 0x5B4A6B, 0x7A5A3A, 0x34506B, 0x6B3A3A, 0x3A3A52, 0x2F4B44]

    /// Index into `fallbackHex` for a title: the web's `h * 31 + charCode`,
    /// wrapping as Int32 over UTF-16 units, then `abs(h) % 8`.
    static func fallbackIndex(_ title: String) -> Int {
        var h: Int32 = 0
        for unit in title.utf16 { h = h &* 31 &+ Int32(unit) }
        return Int(h.magnitude % UInt32(fallbackHex.count))
    }

    enum TextTone { case ink, paper }

    /// Ink or paper text on an sRGB colour (0–255), whichever has more contrast.
    static func textOn(r: Double, g: Double, b: Double) -> TextTone {
        func lin(_ c: Double) -> Double {
            let s = c / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        let l = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        return (l + 0.05) / 0.056 >= 0.97 / (l + 0.05) ? .ink : .paper
    }

    static func textOn(hex: UInt32) -> TextTone {
        textOn(r: Double(hex >> 16 & 0xFF), g: Double(hex >> 8 & 0xFF), b: Double(hex & 0xFF))
    }

    /// Average of RGBA bytes (the cover drawn at 24×24), weighted toward
    /// saturated pixels so a white border doesn't wash the tint out.
    static func weightedAverage(rgba: [UInt8]) -> (r: Int, g: Int, b: Int) {
        var r = 0.0, g = 0.0, b = 0.0, w = 0.0
        var i = 0
        while i + 3 < rgba.count {
            let pr = Double(rgba[i]), pg = Double(rgba[i + 1]), pb = Double(rgba[i + 2])
            let wt = 0.15 + (max(pr, pg, pb) - min(pr, pg, pb)) / 255
            r += pr * wt; g += pg * wt; b += pb * wt; w += wt
            i += 4
        }
        guard w > 0 else { return (0, 0, 0) }
        return (Int((r / w).rounded()), Int((g / w).rounded()), Int((b / w).rounded()))
    }

    /// One spine on Ask Jazy's shelf: size in points, a `fallbackHex` index,
    /// and whether the reading rule flags it.
    struct Spine: Equatable { let width: Double, height: Double, colour: Int, flagged: Bool }

    /// The board's shelf generator (AppJazyPull): a 32-bit LCG, widths then
    /// heights, colours cycling the fallback palette, every `flagEvery`th spine
    /// (offset 1) flagged. Same seeds, same shelf, every time it opens.
    static func spines(count: Int, widths: ClosedRange<Double>, heights: ClosedRange<Double>,
                       flagEvery: Int?, seed: UInt32) -> [Spine] {
        var s = seed
        func next(_ r: ClosedRange<Double>) -> Double {
            s = s &* 1664525 &+ 1013904223
            return (r.lowerBound + Double(s >> 8) / 16_777_216 * (r.upperBound - r.lowerBound)).rounded(.toNearestOrAwayFromZero)
        }
        return (0..<count).map { i in
            let w = next(widths), h = next(heights)
            return Spine(width: w, height: h, colour: i % fallbackHex.count, flagged: flagEvery.map { i % $0 == 1 } ?? false)
        }
    }
}
