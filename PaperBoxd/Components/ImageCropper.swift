import SwiftUI
import UIKit

/// A picked photo waiting for its crop; drives `.fullScreenCover(item:)`.
struct CropTarget: Identifiable {
    enum Kind { case avatar, banner }
    let id = UUID()
    let kind: Kind
    let image: UIImage
}

/// The crop stage (AppEditProfile 03–04): the photo on a dark stage under a
/// round 1:1 or wide 3:1 mask with thirds. Drag, pinch 1–4×, double-tap
/// resets. Choose renders what's under the mask at `output` pixels.
struct ImageCropper: View {
    /// Upright at scale 1 (`UIImage.forCropping()`), so points = pixels.
    let image: UIImage
    let round: Bool
    let output: CGSize
    let onCrop: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    private var liveZoom: CGFloat { clampZoom(zoom * pinch) }

    var body: some View {
        GeometryReader { geo in
            let mask = maskSize(in: geo.size)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.46)
            let insets = geo.safeAreaInsets
            let z = liveZoom
            let s = CropMath.scale(image: image.size, mask: mask, zoom: z)
            let o = CropMath.clamp(offset + drag, image: image.size, mask: mask, zoom: z)

            ZStack {
                Color.paper
                Image(uiImage: image)
                    .resizable()
                    .frame(width: image.size.width * s, height: image.size.height * s)
                    .position(x: center.x + o.width, y: center.y + o.height)
                    .opacity(0.9)
                // Everything outside the mask dims to 60%.
                Rectangle().fill(.black.opacity(0.6))
                    .overlay { maskShape.frame(width: mask.width, height: mask.height).position(center).blendMode(.destinationOut) }
                    .compositingGroup()
                ThirdsGrid(horizontal: round)
                    .stroke(.white.opacity(0.35), lineWidth: 1)
                    .frame(width: mask.width, height: mask.height)
                    .clipShape(maskShape)
                    .position(center)
                maskShape
                    .stroke(.white.opacity(0.8), lineWidth: 1)
                    .frame(width: mask.width, height: mask.height)
                    .position(center)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(mask).simultaneously(with: pinchGesture(mask)))
            .onTapGesture(count: 2) {
                withAnimation(reduceMotion ? nil : .cwOut(CW.d3)) { zoom = 1; offset = .zero }
            }
            .accessibilityElement()
            .accessibilityLabel(round ? "Chosen photo" : "Chosen banner")
            .accessibilityValue("\(Int(zoom * 100)) percent")
            .accessibilityAdjustableAction { dir in
                zoom = clampZoom(zoom + (dir == .increment ? 0.5 : -0.5))
                offset = CropMath.clamp(offset, image: image.size, mask: mask, zoom: zoom)
            }
            .overlay(alignment: .top) {
                Text("Move and scale")
                    .cw(.label)
                    .foregroundStyle(Color.muted)
                    .padding(.top, insets.top + 12)
            }
            .overlay(alignment: .bottom) {
                HStack {
                    Button("Cancel") { dismiss() }
                    Spacer()
                    Button("Choose") {
                        onCrop(render(mask: mask))
                        dismiss()
                    }
                }
                .font(.geist(17, .semibold, relativeTo: .headline))
                .foregroundStyle(Color.ink)
                .frame(minHeight: 44)
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, insets.bottom + 14)
            }
        }
        .ignoresSafeArea() // the stage is the whole screen, as drawn
        .background(Color.paper)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }

    private var maskShape: AnyShape {
        round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
    }

    /// Board sizes on a 402 pt screen: a 320 pt circle, a 372 × 124 strip.
    private func maskSize(in size: CGSize) -> CGSize {
        if round {
            let side = min(size.width - 82, size.height * 0.5)
            return CGSize(width: side, height: side)
        }
        let w = size.width - 30
        return CGSize(width: w, height: w / 3)
    }

    private func clampZoom(_ z: CGFloat) -> CGFloat {
        min(max(z, CropMath.zoomRange.lowerBound), CropMath.zoomRange.upperBound)
    }

    private func dragGesture(_ mask: CGSize) -> some Gesture {
        DragGesture()
            .updating($drag) { v, state, _ in state = v.translation }
            .onEnded { v in offset = CropMath.clamp(offset + v.translation, image: image.size, mask: mask, zoom: zoom) }
    }

    private func pinchGesture(_ mask: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinch) { v, state, _ in state = v.magnification }
            .onEnded { v in
                zoom = clampZoom(zoom * v.magnification)
                offset = CropMath.clamp(offset, image: image.size, mask: mask, zoom: zoom)
            }
    }

    private func render(mask: CGSize) -> UIImage {
        let r = CropMath.sourceRect(image: image.size, mask: mask, zoom: zoom, offset: offset)
        let k = output.width / r.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: output, format: format).image { _ in
            image.draw(in: CGRect(x: -r.minX * k, y: -r.minY * k,
                                  width: image.size.width * k, height: image.size.height * k))
        }
    }
}

/// Lines at a third and two thirds: both ways for the round mask, vertical
/// only for the wide one (as the board draws it).
private struct ThirdsGrid: Shape {
    let horizontal: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for f in [1.0 / 3, 2.0 / 3] {
            p.move(to: CGPoint(x: rect.minX + rect.width * f, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX + rect.width * f, y: rect.maxY))
            if horizontal {
                p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * f))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * f))
            }
        }
        return p
    }
}

private func + (a: CGSize, b: CGSize) -> CGSize { CGSize(width: a.width + b.width, height: a.height + b.height) }

extension UIImage {
    /// Upright, at scale 1 and at most `maxPixels` on the long side, so the
    /// crop maths can treat points as pixels and a 48 MP photo isn't held whole.
    func forCropping(maxPixels: CGFloat = 2400) -> UIImage {
        let px = CGSize(width: size.width * scale, height: size.height * scale)
        let k = min(1, maxPixels / max(px.width, px.height))
        let out = CGSize(width: (px.width * k).rounded(), height: (px.height * k).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: out, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: out))
        }
    }
}
