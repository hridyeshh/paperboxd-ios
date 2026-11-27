import SwiftUI

// The Fusion story in the shared `StoryPlayer`, the Explore lists it ends on
// (AppFusion 15) and the share card (16).

struct FusionStoryPlayer: View {
    let story: FusionStory
    let actions: FusionActions
    var start = 0
    /// Something over the story (the chat) holds it.
    var isPaused = false
    let onClose: () -> Void

    @StateObject private var fusions = FusionsModel()
    @State private var showShare = false
    @State private var showFuse = false

    var body: some View {
        let chapters = FusionChapter.all(for: story)
        StoryPlayer(count: chapters.count, label: "Fusion · \(story.me.first) × \(story.them.first)", name: "Fusion",
                    start: start, isPaused: isPaused || showShare || showFuse, shareTitle: "Share our card",
                    ground: { chapters[$0].ground },
                    holds: { chapters[$0].holds },
                    shareable: { chapters[$0].shareable },
                    onShare: { _ in showShare = true }, onClose: onClose) { i, nav in
            chapters[i].content(story, pageActions(nav))
        }
        .sheet(isPresented: $showShare) { FusionShareSheet(story: story) }
        .sheet(isPresented: $showFuse) { FusionCreateSheet(model: fusions) }
    }

    /// Pages share, skip and fuse again through the player; the rest comes from the root.
    private func pageActions(_ nav: StoryNav) -> FusionActions {
        var a = actions
        a.share = { showShare = true }
        a.next = nav.next
        a.fuseAnother = { showFuse = true }
        return a
    }
}

// MARK: - Explore (15)

struct FusionExploreView: View {
    let story: FusionStory
    let actions: FusionActions
    let onBack: () -> Void

    @State private var tab = 0
    @State private var added: Set<String> = []
    @State private var showShare = false

    private var rows: [FusionBook] { [story.forYou, story.both, story.forThem][tab] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            CWChip(title: "For you", isOn: tab == 0) { tab = 0 }
                            CWChip(title: "For both", isOn: tab == 1) { tab = 1 }
                            CWChip(title: "For \(story.them.first)", isOn: tab == 2) { tab = 2 }
                        }
                        .padding(.horizontal, CW.gutter)
                    }
                    .padding(.bottom, 8)
                    .sensoryFeedback(.selection, trigger: tab)

                    if rows.isEmpty {
                        Text("Nothing here yet. Rate a few more books and this fills in.")
                            .cw(.callout).foregroundStyle(Color.muted)
                            .padding(.horizontal, CW.gutter).padding(.top, 14)
                    }
                    ForEach(rows) { row($0) }
                    Text("Rebuilt when either of you rates something new.")
                        .cw(.footnote).foregroundStyle(Color.muted)
                        .padding(.horizontal, CW.gutter).padding(.top, 14).padding(.bottom, 24)
                }
            }
            .background(Color.paper)
            .navigationTitle("Your Fusion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Image(systemName: "chevron.backward") }
                        .accessibilityLabel("Back to the story")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showShare = true } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share this Fusion")
                }
            }
        }
        .tint(Color.ink)
        .sheet(isPresented: $showShare) { FusionShareSheet(story: story) }
    }

    private func row(_ b: FusionBook) -> some View {
        HStack(spacing: 14) {
            BookCoverView(url: b.coverURL, width: CW.coverS, cornerRadius: CW.coverRadius, title: b.title, author: b.author)
            VStack(alignment: .leading, spacing: 3) {
                Text(b.title).font(.geist(16, .semibold, relativeTo: .headline)).tracking(-0.16)
                    .foregroundStyle(Color.ink).lineLimit(1)
                Text([b.author, who(b)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            if added.contains(b.id) {
                Button("✓ Added") {}.buttonStyle(CWButtonStyle(kind: .soft, size: .sm)).disabled(true)
            } else {
                Button("+ TBR") {
                    added.insert(b.id)
                    actions.addToTBR([b])
                }
                .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
                .accessibilityLabel("Add \(b.title) to your TBR")
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
    }

    private func who(_ b: FusionBook) -> String {
        switch tab {
        case 0: return b.them.map { "\(story.them.first) gave it \($0)" } ?? "\(story.them.first) loved it"
        case 2: return b.you.map { "you gave it \($0)" } ?? "you loved it"
        default: return b.match ?? "for both"
        }
    }
}

// MARK: - Share card (16)

/// The duo card (board F7): two inks, the duo name and the score on paper.
/// No titles, ratings or notes leave the app on it, by design.
struct FusionShareCard: View {
    let story: FusionStory
    var meImage: UIImage? = nil
    var themImage: UIImage? = nil

    static let size = CGSize(width: 402, height: 715)

    var body: some View {
        let g = StoryGround.paper
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Paperboxd Fusion")
                Spacer()
                Text(Date().formatted(.dateTime.month(.abbreviated).year()))
            }
            .storyKicker(1)
            Rectangle().frame(height: 1).opacity(0.3).padding(.top, 10)
            Overprint(score: story.score, diameter: 200, me: story.me, them: story.them,
                      meImage: meImage, themImage: themImage, meet: false, face: 44, ring: g.bg)
                .frame(maxWidth: .infinity)
                .padding(.top, 34)
            Text("\(story.me.first) × \(story.them.first)").storyBold(24).padding(.top, 34)
            Text("\(StoryMath.duoName(story.score)).").storyDisplay(72, leading: 0.9).padding(.top, 8)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(story.score)%").font(.geist(64, .black)).tracking(-3.5).fixedSize()
                Text(StoryMath.brand(story.scoreLine)).font(.geist(17, .medium)).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 18)
            Spacer(minLength: 0)
            Rectangle().frame(height: 1).opacity(0.3)
            HStack {
                Text("Fuse with me on Paperboxd").font(.geist(15, .bold))
                Spacer()
                StoryMark(width: 28)
            }
            .padding(.top, 14)
        }
        .padding(30)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(g.bg)
        .foregroundStyle(g.fg)
        .environment(\.colorScheme, .light)
        .environment(\.storyStill, true)
        .dynamicTypeSize(.large)
    }
}

struct FusionShareSheet: View {
    let story: FusionStory
    @Environment(\.dismiss) private var dismiss
    @State private var rendered: UIImage?
    @State private var drawing = true
    @State private var showSend = false
    @State private var showSystemShare = false
    @State private var toast: String?

    var body: some View {
        VStack(spacing: 0) {
            BookSheetHeader(title: "Share our card") { dismiss() }
            ScrollView {
                VStack(spacing: 0) {
                    preview
                    Text("No ratings, titles or notes are on the card")
                        .cw(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                        .padding(.top, 12)
                    VStack(spacing: 10) {
                        Button { showSend = true } label: { Label("Send on Paperboxd", systemImage: "paperplane") }
                            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                        Button { showSystemShare = true } label: { Label("Share this", systemImage: "square.and.arrow.up") }
                            .buttonStyle(CWButtonStyle(kind: .line, fullWidth: true))
                            .disabled(rendered == nil)
                    }
                    .padding(.horizontal, CW.gutter)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .cwToast($toast)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .task {
            async let me = ShareService.loadImage(story.me.avatarURL)
            async let them = ShareService.loadImage(story.them.avatarURL)
            let card = FusionShareCard(story: story, meImage: await me, themImage: await them)
            rendered = ShareService.render(card, baseSize: FusionShareCard.size, scale: 1080 / FusionShareCard.size.width)
            drawing = false
        }
        .sheet(isPresented: $showSend) {
            SendSheetView(attachment: AttachmentRef(kind: AttachKind.fusion, refID: story.id), onSent: { toast = "Sent" })
        }
        .sheet(isPresented: $showSystemShare) {
            if let rendered { SystemShareSheet(items: [rendered]) }
        }
    }

    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ZStack {
            if let rendered {
                Image(uiImage: rendered).resizable().scaledToFit()
                    .clipShape(shape)
                    .coverShadow(lifted: true)
                    .accessibilityLabel("Fusion card, \(story.score)% with \(story.them.first)")
            } else if drawing {
                PBSpinner()
            } else {
                Text("Could not draw the card.").cw(.footnote).foregroundStyle(Color.muted)
            }
        }
        .frame(width: 220, height: 220 * FusionShareCard.size.height / FusionShareCard.size.width)
        .padding(.top, 4)
    }
}

#if DEBUG
#Preview("Fusion — story") {
    FusionStoryPlayer(story: PreviewData.fusionStory, actions: FusionActions(), onClose: {})
}

#Preview("Fusion — explore") {
    FusionExploreView(story: PreviewData.fusionStory, actions: FusionActions(), onBack: {})
}

#Preview("Fusion — share card") {
    FusionShareCard(story: PreviewData.fusionStory)
}
#endif
