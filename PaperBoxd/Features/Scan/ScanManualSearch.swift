import SwiftUI

/// "Type the title instead" (AppScanCamera 08) — a native large sheet on
/// surface. Searches `/books/search`; a tap feeds that edition's ISBN into the
/// scan analysis (the backend scores by ISBN).
struct ManualSearchSheet: View {
    /// Called with the chosen book's ISBN and title.
    let onPick: (String, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var hits: [ScanSearchHit] = []
    @State private var loading = false
    @State private var searched = false
    @State private var noISBNNote = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            field.padding(.top, 16)
            content
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 20)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .onAppear { focused = true }
    }

    private var header: some View {
        HStack {
            Text("Find your book").cw(.title2).foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(CWButtonStyle(kind: .soft, size: .sm, icon: true))
            .accessibilityLabel("Close")
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted).accessibilityHidden(true)
            TextField("Title, author or ISBN", text: $query)
                .font(.geist(16))
                .foregroundStyle(Color.ink)
                .focused($focused)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit(run)
            if loading { PBSpinner() }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous)
                .strokeBorder(focused ? Color.ink : Color.line2, lineWidth: focused ? 1.5 : 1)
        )
        .animation(.cwOut(CW.d2), value: focused)
    }

    @ViewBuilder private var content: some View {
        if noISBNNote { note("No ISBN for that edition — try another result.") }
        if searched && hits.isEmpty && !loading { note("Nothing found. Try a different search.") }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(hits) { hit in
                    Button { pick(hit) } label: { row(hit) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 14)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func row(_ hit: ScanSearchHit) -> some View {
        HStack(spacing: 14) {
            BookCoverView(url: hit.coverURL, width: 40, cornerRadius: 0, title: hit.title, author: hit.author)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).font(.geist(16, .semibold, relativeTo: .headline)).foregroundStyle(Color.ink).lineLimit(2)
                Text(hit.author).cw(.footnote).foregroundStyle(Color.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.right")
                .foregroundStyle(hit.isbn == nil ? Color.muted : Color.ink)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 72)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
        .contentShape(Rectangle())
        .opacity(hit.isbn == nil ? 0.55 : 1)
    }

    private func note(_ t: String) -> some View {
        Text(t).cw(.footnote).foregroundStyle(Color.muted)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        loading = true; noISBNNote = false
        Task {
            let results = (try? await ScanService.search(query: q)) ?? []
            await MainActor.run { hits = results; loading = false; searched = true }
        }
    }

    private func pick(_ hit: ScanSearchHit) {
        guard let isbn = hit.isbn else {
            withAnimation { noISBNNote = true }
            return
        }
        onPick(isbn, hit.title)
    }
}
