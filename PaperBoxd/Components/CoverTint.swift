import SwiftUI
import UIKit

/// A cover's own colour, as the web's `sampleCover`: the image drawn at 24×24,
/// averaged with saturated pixels weighted up, plus the text tone that reads
/// on it (`textOn`). No image, or a failed one, gives the typeset colour.
/// Home's reading card uses it now; the Book page in Phase 7.
struct CoverTint: Equatable {
    let color: Color
    let tone: CoverMath.TextTone

    /// Fixed ink or paper: a cover's colour doesn't change with the scheme.
    var text: Color { tone == .ink ? Color(rgb: 0x111110) : Color(rgb: 0xF6F6F4) }

    static func fallback(title: String) -> CoverTint {
        let hex = CoverMath.fallbackHex[CoverMath.fallbackIndex(title)]
        return CoverTint(color: Color(rgb: hex), tone: CoverMath.textOn(hex: hex))
    }

    /// Goes through `URLSession.shared`, so a cover already on screen comes
    /// from the URLCache instead of the network.
    static func load(url: String?, title: String) async -> CoverTint {
        guard let s = url, !s.isEmpty,
              let u = URL(string: s.replacingOccurrences(of: "http://", with: "https://")),
              let (data, _) = try? await URLSession.shared.data(from: u),
              let image = UIImage(data: data)?.cgImage,
              let rgb = sample(image) else { return fallback(title: title) }
        return CoverTint(color: Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255),
                         tone: CoverMath.textOn(r: Double(rgb.r), g: Double(rgb.g), b: Double(rgb.b)))
    }

    /// From an image already in hand (a story's preloaded cover).
    static func from(_ image: UIImage, title: String) -> CoverTint {
        guard let cg = image.cgImage, let rgb = sample(cg) else { return fallback(title: title) }
        return CoverTint(color: Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255),
                         tone: CoverMath.textOn(r: Double(rgb.r), g: Double(rgb.g), b: Double(rgb.b)))
    }

    private static func sample(_ image: CGImage) -> (r: Int, g: Int, b: Int)? {
        let side = 24
        var px = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? CoverMath.weightedAverage(rgba: px) : nil
    }
}
