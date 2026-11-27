import SwiftUI

/// Monthly Wrapped ("Editions"): the month as a numbered paperback in
/// `StoryPlayer`, the empty month, and a share image for any page or card.
struct WrappedView: View {
    @StateObject private var viewModel: WrappedViewModel
    @StateObject private var fusions = FusionsModel()
    @Environment(\.dismiss) private var dismiss
    @State private var covers: [String: UIImage] = [:]
    @State private var sharing: WrappedShare?
    @State private var showFuse = false
    private let start: Int

    /// `preloaded` skips the fetch when the caller already has the month (the profile card).
    init(month: String? = nil, preloaded: Wrapped? = nil, start: Int = 0) {
        _viewModel = StateObject(wrappedValue: WrappedViewModel(month: month, preloaded: preloaded))
        self.start = start
    }

    var body: some View {
        Group {
            if let w = viewModel.wrapped, w.hasData {
                let v = WrappedVolume(w: w, covers: covers)
                let chapters = WrappedChapter.all(for: v)
                StoryPlayer(count: chapters.count, label: v.label, name: "Wrapped", start: start,
                            isPaused: sharing != nil || showFuse,
                            ground: { chapters[$0].ground },
                            holds: { chapters[$0].holds },
                            shareable: { chapters[$0].shareable },
                            onShare: { sharing = .page($0) },
                            onClose: { dismiss() }) { i, nav in
                    chapters[i].content(v, WrappedActions(next: nav.next, share: { sharing = $0 }, fuse: { showFuse = true }))
                }
                .environment(\.storyCovers, covers)
                .task(id: w.month + w.year) { covers = await Self.preload(w) }
                .sheet(item: $sharing) { WrappedShareSheet(item: $0, v: v, chapters: chapters, covers: covers) }
                .sheet(isPresented: $showFuse) { FusionCreateSheet(model: fusions) }
            } else if let w = viewModel.wrapped {
                WrappedQuietScreen(label: "Paperboxd Monthly · \(w.month)",
                                   title: "Nothing logged in \(w.month) yet.",
                                   message: "Read a few pages and this volume writes itself.",
                                   onClose: { dismiss() })
            } else if let error = viewModel.errorMessage, !viewModel.isLoading {
                WrappedQuietScreen(label: "Paperboxd Monthly", title: "Shelf jammed.", message: error,
                                   onRetry: { Task { await viewModel.load() } }, onClose: { dismiss() })
            } else {
                ZStack {
                    StoryGround.paper.bg.ignoresSafeArea()
                    BookLoader(width: 52, caption: "Binding your month")
                }
                .environment(\.colorScheme, .light)
                .statusBarHidden()
            }
        }
        .task { await viewModel.load() }
    }

    /// Every cover the story draws, fetched once so pages and share images both have them.
    private static func preload(_ w: Wrapped) async -> [String: UIImage] {
        let urls = Set(w.books.map(\.cover) + [w.topRated?.cover, w.abandoned?.cover].compactMap { $0 }).filter { !$0.isEmpty }
        return await withTaskGroup(of: (String, UIImage?).self) { group in
            for url in urls { group.addTask { (url, await ShareService.loadImage(url)) } }
            var out: [String: UIImage] = [:]
            for await (url, image) in group { if let image { out[url] = image } }
            return out
        }
    }
}

// MARK: - Empty month / error

/// One paper page in the app's words, three empty slots, Close only.
private struct WrappedQuietScreen: View {
    let label: String
    let title: String
    let message: String
    var onRetry: (() -> Void)? = nil
    let onClose: () -> Void

    var body: some View {
        let g = StoryGround.paper
        ZStack {
            g.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("Still being written").storyKicker()
                Text(title).storyDisplay(40)
                Text(message).storyLine(18)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach([118, 96, 132], id: \.self) { h in
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .strokeBorder(g.fg.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            .frame(width: 26, height: CGFloat(h))
                    }
                }
                .padding(.top, 10)
                .accessibilityHidden(true)
                if let onRetry {
                    Button("Try again", action: onRetry)
                        .buttonStyle(StoryButtonStyle(ground: g, fullWidth: false))
                        .padding(.top, 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 76)
            .padding(.bottom, 48)
        }
        .overlay(alignment: .top) { StoryHead(label: label, name: "Wrapped", onClose: onClose).padding(.top, 14) }
        .overlay(alignment: .bottom) {
            HStack { Spacer(); StoryMark() }.opacity(0.6).padding(.horizontal, 24).padding(.bottom, 14)
        }
        .foregroundStyle(g.fg)
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .statusBarHidden()
    }
}

// MARK: - Share

/// "Share this page" and the two cards: a 9:16 image in the share chrome.
private struct WrappedShareSheet: View {
    let item: WrappedShare
    let v: WrappedVolume
    let chapters: [WrappedChapter]
    let covers: [String: UIImage]
    @State private var ground: BookShareCardView.Ground = .ink

    var body: some View {
        ShareCardSheet(link: nil, title: title, showsGround: false, formats: [.story], ground: $ground) { _ in
            let size = StoryShareFrame<EmptyView>.size
            return ShareService.render(card.environment(\.storyCovers, covers), baseSize: size, scale: 1080 / size.width)
        }
    }

    private var title: String {
        switch item {
        case .page: "Share this page"
        case .readerCard: "Share your card"
        case .backCover: "Share this card"
        }
    }

    @ViewBuilder private var card: some View {
        switch item {
        case .page(let i):
            let chapter = chapters[min(max(i, 0), chapters.count - 1)]
            StoryShareFrame(label: v.label, handle: v.w.reader.handle, ground: chapter.ground) {
                chapter.content(v, WrappedActions())
            }
        case .readerCard:
            StoryShareFrame(label: v.label, handle: v.w.reader.handle, ground: v.ink.deepGround) {
                ReaderCardFront(v: v)
                    .scaleEffect(1.1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .backCover(let style):
            BackCoverCard(v: v, style: style, rounded: false)
                .environment(\.storyStill, true)
                .dynamicTypeSize(.large)
        }
    }
}

#if DEBUG
#Preview("Wrapped — chapters") {
    WrappedView(preloaded: PreviewData.wrapped)
}
#endif
