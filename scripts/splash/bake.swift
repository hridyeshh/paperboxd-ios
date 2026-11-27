// Bakes the splash clip into Cover Wall ink on paper, one file per scheme.
// Run from the repo root: swift scripts/splash/bake.swift
//
// Why baked, not tinted at playback: an AVVideoComposition with a CI filter
// makes the player item fail (-12784) in the Xcode 27 simulator, even with an
// identity filter, so the runtime path could never be checked. The chain is
// the canvas's splash-gif.swift: stretch the luminance so the source's old
// ink (~0.06) reads 0 and its beige (~0.90) reads 1, then map 0…1 onto ink…paper.
// Paper lands on Color.paper (#F6F6F4 / #0E0E0D), the launch colour.
import AVFoundation
import CoreImage

let source = URL(fileURLWithPath: "scripts/splash/source.mp4")
let outDir = URL(fileURLWithPath: "PaperBoxd/Features/Splash")
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: Int) -> CIColor {
    CIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, colorSpace: srgb)!
}

func tint(_ image: CIImage, ink: Int, paper: Int) -> CIImage {
    let lo: CGFloat = 0.06, hi: CGFloat = 0.90, s = 1 / (hi - lo), b = -lo * s
    let v = CIVector(x: 0.2126 * s, y: 0.7152 * s, z: 0.0722 * s, w: 0)
    return image
        // The stretch was tuned on gamma-encoded values; CI works in linear.
        .applyingFilter("CILinearToSRGBToneCurve")
        .applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": v, "inputGVector": v, "inputBVector": v,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: b, y: b, z: b, w: 0),
        ])
        .applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
        ])
        .applyingFilter("CIFalseColor", parameters: ["inputColor0": color(ink), "inputColor1": color(paper)])
}

func bake(_ name: String, ink: Int, paper: Int) async throws {
    let asset = AVURLAsset(url: source)
    let track = try await asset.loadTracks(withMediaType: .video)[0]
    let size = try await track.load(.naturalSize)
    let composition = try await AVVideoComposition.videoComposition(with: asset) { request in
        request.finish(with: tint(request.sourceImage, ink: ink, paper: paper), context: nil)
    }

    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    output.videoComposition = composition
    reader.add(output)

    let url = outDir.appendingPathComponent("\(name).mp4")
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: size.width,
        AVVideoHeightKey: size.height,
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 600_000],
    ])
    input.expectsMediaDataInRealTime = false
    writer.add(input)

    reader.startReading()
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    var frames = 0
    while let sample = output.copyNextSampleBuffer() {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
        input.append(sample)
        frames += 1
    }
    input.markAsFinished()
    await writer.finishWriting()
    guard reader.status == .completed, writer.status == .completed else {
        throw reader.error ?? writer.error ?? CocoaError(.fileWriteUnknown)
    }
    print(name, frames, "frames")
}

// ponytail: calibration knob. H.264 decodes #F6F6F4 to #F5F5F2, so light paper is
// baked a notch brighter to land on Color.paper, and dark paper (#0E0E0D read
// back ~4 levels light) a notch darker; re-check with a simulator screenshot
// (clip ground vs page) if the encoder or source changes.
try await bake("splash-light", ink: 0x111110, paper: 0xF7F7F6)
try await bake("splash-dark", ink: 0xF2F1EC, paper: 0x0B0B0A)
