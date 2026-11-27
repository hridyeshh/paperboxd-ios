import SwiftUI

/// AppReader 01: public-domain books get a Read now card and "Read free",
/// which opens the reader. Store links sit under it as quiet rows. Hidden when
/// the book has no links (an uncached external result).
struct ReadNowSection: View {
    let book: Book
    let onReadFree: () -> Void

    var body: some View {
        if let links = book.readLinks {
            let free = links.isPublicDomain && links.gutenbergHtmlUrl != nil
            VStack(alignment: .leading, spacing: 12) {
                if free {
                    HStack(spacing: 14) {
                        BookCoverView(url: book.coverURL, width: 56, cornerRadius: 0, title: book.title)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Public domain").cw(.label).foregroundStyle(Color.muted)
                            Text("Read now").cw(.title3).foregroundStyle(Color.ink)
                            Text("The full text, free").cw(.footnote).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .bookCard()
                    .accessibilityElement(children: .combine)

                    Button(action: onReadFree) {
                        Label("Read free", systemImage: "book.pages")
                    }
                    .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                } else {
                    Text("Read now").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
                }

                if !links.stores.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(links.stores.enumerated()), id: \.offset) { idx, store in
                            Link(destination: store.url) {
                                HStack {
                                    Text(store.label).font(.geist(15, .medium, relativeTo: .callout)).foregroundStyle(Color.ink)
                                    Spacer()
                                    Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(Color.muted)
                                }
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .overlay(alignment: .top) { if idx > 0 { Rectangle().fill(Color.line).frame(height: 1) } }
                        }
                    }
                    .padding(.top, free ? 4 : 0)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
        }
    }
}
