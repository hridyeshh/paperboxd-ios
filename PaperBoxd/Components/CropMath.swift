import CoreGraphics

/// Crop maths for `ImageCropper`, Foundation-only so `scripts/selfcheck.sh`
/// can check it. At zoom 1 the image just covers the mask, centred on it;
/// `offset` moves the image in points.
enum CropMath {
    static let zoomRange: ClosedRange<CGFloat> = 1...4

    /// Points per image pixel at this zoom.
    static func scale(image: CGSize, mask: CGSize, zoom: CGFloat) -> CGFloat {
        max(mask.width / image.width, mask.height / image.height) * zoom
    }

    /// Keeps the mask covered: the image can't be dragged past its own edge.
    static func clamp(_ offset: CGSize, image: CGSize, mask: CGSize, zoom: CGFloat) -> CGSize {
        let s = scale(image: image, mask: mask, zoom: zoom)
        let mx = max(0, (image.width * s - mask.width) / 2)
        let my = max(0, (image.height * s - mask.height) / 2)
        return CGSize(width: min(max(offset.width, -mx), mx), height: min(max(offset.height, -my), my))
    }

    /// The part of the image, in its own pixels, that sits under the mask.
    static func sourceRect(image: CGSize, mask: CGSize, zoom: CGFloat, offset: CGSize) -> CGRect {
        let s = scale(image: image, mask: mask, zoom: zoom)
        let o = clamp(offset, image: image, mask: mask, zoom: zoom)
        let w = mask.width / s, h = mask.height / s
        return CGRect(x: image.width / 2 - o.width / s - w / 2,
                      y: image.height / 2 - o.height / s - h / 2,
                      width: w, height: h)
    }
}
