import SwiftUI

/// AppBook 10: the book's share card with its four statuses, paper or ink
/// ground, story or square, and the native actions.
struct BookShareSheet: View {
    let book: Book
    let user: User?
    var status: ShareStatus? = nil
    var userRating: Int? = nil

    @State private var coverImage: UIImage?
    @State private var ground: BookShareCardView.Ground = .paper
    @State private var chosen: ShareStatus?

    var body: some View {
        ShareCardSheet(
            link: URL(string: "https://paperboxd.in/b/\(book.slug ?? book.id)"),
            prepare: {
                chosen = status
                coverImage = await ShareService.loadImage(book.coverURL)
            },
            renderKey: "\(ground)-\(chosen?.rawValue ?? "")",
            send: AttachmentRef(kind: AttachKind.book, refID: book.id),
            ground: $ground,
            render: { format in
                let canvas = BookShareCardView.canvas(format)
                return ShareService.render(
                    BookShareCardView(
                        title: book.title,
                        author: book.authorLine,
                        year: book.publishedYear,
                        coverImage: coverImage,
                        handle: user?.username.map { "@\($0)" },
                        rating: userRating,
                        note: nil,
                        statusLabel: chosen?.label ?? "",
                        ground: ground,
                        format: format
                    ),
                    baseSize: canvas,
                    scale: 1080 / canvas.width
                )
            },
            controls: {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ShareStatus.allCases, id: \.self) { s in
                            CWChip(title: s.label, isOn: chosen == s) { chosen = chosen == s ? nil : s }
                        }
                    }
                    .padding(.horizontal, CW.gutter)
                }
            }
        )
    }
}

/// Share chrome shared by every card: header, the preview, option chips, and
/// Save · Copy link · Send · (Instagram Stories) · More.
struct ShareCardSheet<Controls: View>: View {
    /// Copied by Copy link and attached to More.
    let link: URL?
    var title = "Share"
    /// False when the card has one ground (Wrapped's pages bring their own).
    var showsGround = true
    /// The formats offered; one hides the Story / Square chips.
    var formats: [BookShareCardView.Format] = [.story, .square]
    /// Runs once before the first render, e.g. fetching a cover image.
    var prepare: @MainActor () async -> Void = {}
    /// Changes whenever the card's own options change, so the preview re-renders.
    var renderKey: String = ""
    /// When set, Send DMs this object on Paperboxd.
    var send: AttachmentRef? = nil
    @Binding var ground: BookShareCardView.Ground
    /// Draws the card for a format. Called again when the format or `renderKey` changes.
    let render: @MainActor (BookShareCardView.Format) -> UIImage?
    /// Card-specific chip rows above the ground and format row.
    @ViewBuilder let controls: () -> Controls

    @Environment(\.dismiss) private var dismiss

    @State private var format: BookShareCardView.Format = .story
    @State private var rendered: UIImage?
    @State private var isPreparing = true
    @State private var showSystemShare = false
    @State private var showSend = false
    @State private var toast: String?

    var body: some View {
        VStack(spacing: 0) {
            BookSheetHeader(title: title) { dismiss() }
            ScrollView {
                VStack(spacing: 0) {
                    preview
                    VStack(alignment: .leading, spacing: 4) {
                        controls()
                        if showsGround || formats.count > 1 {
                            HStack(spacing: 8) {
                                if showsGround {
                                    CWChip(title: "Paper", isOn: ground == .paper) { ground = .paper }
                                    CWChip(title: "Ink", isOn: ground == .ink) { ground = .ink }
                                }
                                if formats.count > 1 {
                                    CWChip(title: "Story", isOn: format == .story) { setFormat(.story) }
                                    CWChip(title: "Square", isOn: format == .square) { setFormat(.square) }
                                }
                            }
                            .padding(.horizontal, CW.gutter)
                        }
                    }
                    .padding(.top, 14)
                    actions
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .cwToast($toast)
        .sensoryFeedback(.selection, trigger: renderKey)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .task {
            format = formats.first ?? .story
            await prepare()
            rerender()
            isPreparing = false
        }
        .onChange(of: renderKey) { _, _ in if !isPreparing { rerender() } }
        .onChange(of: ground) { _, _ in if !isPreparing { rerender() } }
        .sheet(isPresented: $showSystemShare) { SystemShareSheet(items: systemShareItems) }
        .sheet(isPresented: $showSend) {
            if let send { SendSheetView(attachment: send, onSent: { toast = "Sent" }) }
        }
    }

    // MARK: Preview

    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack {
            if let rendered {
                Image(uiImage: rendered)
                    .resizable()
                    .scaledToFit()
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
                    .coverShadow(lifted: true)
                    .accessibilityLabel("Share card preview")
            } else if isPreparing {
                PBSpinner()
            } else {
                Text("Could not draw the card.").cw(.footnote).foregroundStyle(Color.muted)
            }
        }
        .frame(height: format == .story ? 360 : 260)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .animation(.cwOut(CW.d2), value: rendered)
    }

    // MARK: Actions

    private var actions: some View {
        HStack(alignment: .top, spacing: 8) {
            option("Save", icon: "arrow.down.to.line", needsImage: true, run: saveImage)
            if link != nil {
                option("Copy link", icon: "link", needsImage: false, run: copyLink)
            }
            if send != nil {
                option("Send", icon: "paperplane", needsImage: false) { showSend = true }
            }
            if ShareService.canShareToInstagramStories {
                Button(action: shareToInstagram) {
                    optionLabel("Stories") { InstagramGlyph(size: 20, color: Color.ink) }
                }
                .buttonStyle(.plain)
                .disabled(rendered == nil)
            }
            option("More", icon: "ellipsis", needsImage: false) { showSystemShare = true }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 18)
        .padding(.bottom, 28)
    }

    private func option(_ label: String, icon: String, needsImage: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            optionLabel(label) { Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ink) }
        }
        .buttonStyle(.plain)
        .disabled(needsImage && rendered == nil)
    }

    private func optionLabel<Icon: View>(_ label: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 6) {
            icon().frame(width: 52, height: 52).background(Color.surface2, in: Circle())
            Text(label).font(.geist(12, .medium, relativeTo: .caption)).foregroundStyle(Color.ink2).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private var systemShareItems: [Any] {
        var items: [Any] = []
        if let rendered { items.append(rendered) }
        if let link { items.append(link) }
        return items
    }

    private func setFormat(_ f: BookShareCardView.Format) {
        guard format != f else { return }
        format = f
        rerender()
    }

    private func shareToInstagram() {
        guard let rendered else { return }
        ShareService.shareToInstagramStories(image: rendered, sourceAppID: "com.paperboxd.PaperBoxd")
        dismiss()
    }

    private func saveImage() {
        guard let rendered else { return }
        ShareService.saveToPhotos(rendered) { success in
            toast = success ? "Saved to Photos" : "Couldn’t save image"
        }
    }

    private func copyLink() {
        guard let link else { return }
        UIPasteboard.general.string = link.absoluteString
        toast = "Link copied"
    }

    @MainActor
    private func rerender() {
        rendered = render(format)
    }
}

extension ShareCardSheet where Controls == EmptyView {
    init(link: URL?,
         title: String = "Share",
         showsGround: Bool = true,
         formats: [BookShareCardView.Format] = [.story, .square],
         prepare: @escaping @MainActor () async -> Void = {},
         renderKey: String = "",
         send: AttachmentRef? = nil,
         ground: Binding<BookShareCardView.Ground>,
         render: @escaping @MainActor (BookShareCardView.Format) -> UIImage?) {
        self.init(link: link, title: title, showsGround: showsGround, formats: formats, prepare: prepare, renderKey: renderKey,
                  send: send, ground: ground, render: render, controls: { EmptyView() })
    }
}

/// The Instagram camera glyph (rounded square + lens + flash dot), drawn so we
/// don't need to bundle the trademarked logo asset.
struct InstagramGlyph: View {
    var size: CGFloat
    var color: Color = .white

    var body: some View {
        let lw = size * 0.09
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(color, lineWidth: lw)
                .frame(width: size, height: size)
            Circle()
                .strokeBorder(color, lineWidth: lw)
                .frame(width: size * 0.46, height: size * 0.46)
            Circle()
                .fill(color)
                .frame(width: size * 0.12, height: size * 0.12)
                .offset(x: size * 0.27, y: -size * 0.27)
        }
        .frame(width: size, height: size)
    }
}
