import SwiftUI
import CoreImage.CIFilterBuiltins

/// AppProfileSheets 03: your code. Avatar, handle, the QR in ink on white,
/// "Scan to follow" and the link in mono; then Copy link, Download, Send on
/// Paperboxd and More.
struct ShareProfileSheet: View {
    let username: String
    let displayName: String
    var avatarURL: String? = nil
    /// When set, Send DMs the profile on Paperboxd.
    var profileID: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var showSystemShare = false
    @State private var showSend = false
    @State private var toast: String?

    // The code card keeps fixed light colours so it always scans and saves the
    // same, in light or dark.
    private static let cardInk = Color(rgb: 0x111110)
    private static let cardGround = Color.white

    private var profileURL: URL? { URL(string: "https://paperboxd.in/u/\(username)") }

    var body: some View {
        VStack(spacing: 0) {
            BookSheetHeader(title: "Share profile") { dismiss() }
            ScrollView {
                VStack(spacing: 18) {
                    card
                        .coverShadow(lifted: true)
                        .padding(.top, 8)
                    actions
                }
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .cwToast($toast)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .sheet(isPresented: $showSystemShare) {
            if let url = profileURL { ShareSheet(items: [url]).presentationDetents([.medium, .large]) }
        }
        .sheet(isPresented: $showSend) {
            if let profileID {
                SendSheetView(attachment: AttachmentRef(kind: AttachKind.profile, refID: profileID), onSent: { toast = "Sent" })
            }
        }
    }

    // MARK: - Card

    private var card: some View {
        VStack(spacing: 12) {
            AvatarView(url: avatarURL, size: 64, name: displayName)
            Text("@\(username)")
                .font(.geist(17, .semibold))
                .foregroundStyle(Self.cardInk)
            qrMatrix.frame(width: 180, height: 180)
            Text("Scan to follow")
                .font(.geistMono(11, .medium))
                .tracking(1.32)
                .textCase(.uppercase)
                .foregroundStyle(Self.cardInk.opacity(0.6))
            Text("paperboxd.in/u/\(username)")
                .font(.geistMono(13))
                .foregroundStyle(Self.cardInk.opacity(0.6))
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 18)
        .frame(width: 270)
        .background(Self.cardGround, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Self.cardInk.opacity(0.1), lineWidth: 1))
        // A saved card never scales with Dynamic Type.
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profile code for @\(username), paperboxd.in/u/\(username)")
    }

    private var qrMatrix: some View {
        Group {
            if let qr = Self.makeQRTemplate(from: profileURL?.absoluteString ?? "") {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(Self.cardInk)
            } else {
                Rectangle().fill(Self.cardInk.opacity(0.06))
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(alignment: .top, spacing: 18) {
            option("Copy link", icon: "link") {
                UIPasteboard.general.string = profileURL?.absoluteString
                toast = "Link copied"
            }
            option("Download", icon: "arrow.down.to.line") { saveCardToPhotos() }
            if profileID != nil {
                option("Send", icon: "paperplane") { showSend = true }
            }
            option("More", icon: "ellipsis") { showSystemShare = true }
        }
        .padding(.horizontal, CW.gutter)
    }

    private func option(_ label: String, icon: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.ink)
                    .frame(width: 52, height: 52)
                    .background(Color.surface2, in: Circle())
                Text(label)
                    .font(.geist(12, .medium, relativeTo: .caption))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Download (render card → Photos)

    private func saveCardToPhotos() {
        let renderer = ImageRenderer(content: card.padding(24).background(Color(rgb: 0xF6F6F4)))
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            toast = "Couldn't render card"
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        toast = "Saved to Photos"
    }

    // MARK: - QR generation

    /// Black QR on transparent background as a template image (foreground colour applied by SwiftUI).
    private static func makeQRTemplate(from string: String) -> UIImage? {
        guard !string.isEmpty else { return nil }
        let ctx = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "H"
        guard let output = filter.outputImage else { return nil }
        // Invert (black↔white) then mask-to-alpha so modules become opaque, paper transparent.
        guard let inverted = CIFilter(name: "CIColorInvert", parameters: [kCIInputImageKey: output])?.outputImage,
              let masked = CIFilter(name: "CIMaskToAlpha", parameters: [kCIInputImageKey: inverted])?.outputImage
        else { return nil }
        let scaled = masked.transformed(by: CGAffineTransform(scaleX: 14, y: 14))
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg).withRenderingMode(.alwaysTemplate)
    }
}
