import SwiftUI

/// Which bundled legal document a sheet is showing. `Identifiable` so it can
/// drive `.sheet(item:)` from the signup consent row.
enum LegalDocKind: String, Identifiable {
    case privacy, terms

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .terms:   return "Terms of Service"
        }
    }

    var text: String {
        switch self {
        case .privacy: return LegalText.privacyPolicy
        case .terms:   return LegalText.termsOfService
        }
    }
}

/// Full legal document as a large native sheet on surface (AppAuth 08). Content
/// is bundled (LegalText), so this works offline — no web dependency.
struct LegalSheetView: View {
    let kind: LegalDocKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(kind.title).cw(.headline).foregroundStyle(Color.ink)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(CWButtonStyle(kind: .soft, size: .sm))
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Mirrors the banner on paperboxd.in/privacy. No effective
                    // date is set yet, so the text must not read as binding.
                    Text("Draft — not yet in effect. This document is under review and is not legally binding until an effective date is published.")
                        .font(.geist(13, relativeTo: .footnote))
                        .foregroundStyle(Color.ink2)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.surface2, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))

                    LegalMarkdownView(text: kind.text)
                }
                .padding(.horizontal, CW.gutter)
                .padding(.bottom, 32)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }
}

/// Minimal markdown renderer for the bundled legal text: headings, bullets,
/// paragraphs, and horizontal rules. Tables render as plain monospaced rows
/// (deliberate — the bundled-native path has no table layout engine).
struct LegalMarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, raw in
                lineView(raw)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func lineView(_ raw: String) -> some View {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty {
            Spacer().frame(height: 10)
        } else if line == "---" {
            Rectangle().fill(Color.line).frame(height: 1).padding(.vertical, 8)
        } else if line.hasPrefix("### ") {
            Text(clean(String(line.dropFirst(4))))
                .font(.geist(15, .semibold, relativeTo: .subheadline))
                .foregroundStyle(Color.ink)
                .padding(.top, 10).padding(.bottom, 2)
        } else if line.hasPrefix("## ") {
            Text(clean(String(line.dropFirst(3))))
                .font(.geist(17, .semibold, relativeTo: .headline))
                .foregroundStyle(Color.ink)
                .padding(.top, 16).padding(.bottom, 4)
        } else if line.hasPrefix("# ") {
            Text(clean(String(line.dropFirst(2))))
                .cw(.title3)
                .foregroundStyle(Color.ink)
                .padding(.bottom, 6)
        } else if line.hasPrefix("|") {
            if line.allSatisfy({ "|-: ".contains($0) }) {
                EmptyView()
            } else {
                Text(line)
                    .font(.geistMono(11, relativeTo: .caption2))
                    .foregroundStyle(Color.muted)
                    .padding(.vertical, 1)
            }
        } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(Color.muted)
                Text(clean(String(line.dropFirst(2))))
                    .font(.geist(15, relativeTo: .subheadline))
                    .lineSpacing(4)
                    .foregroundStyle(Color.ink2)
            }
            .padding(.vertical, 2)
        } else {
            Text(clean(line))
                .font(.geist(15, relativeTo: .subheadline))
                .lineSpacing(4)
                .foregroundStyle(Color.ink2)
                .padding(.vertical, 3)
        }
    }

    /// Strip inline markdown that the block renderer doesn't handle:
    /// `**bold**` markers and `[label](url)` → `label`.
    private func clean(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "**", with: "")
        if let re = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\([^)]+\)"#) {
            let range = NSRange(out.startIndex..., in: out)
            out = re.stringByReplacingMatches(in: out, range: range, withTemplate: "$1")
        }
        return out
    }
}
