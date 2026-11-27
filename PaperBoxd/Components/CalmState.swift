import SwiftUI

/// Empty, error and offline, said calmly in one line. A hiccup never removes
/// a feature: the error keeps Retry, offline keeps the screen.
struct CalmState: View {
    enum Kind {
        /// An outlined cover slot, one line, optional sub-line and ink button.
        case empty(title: String, message: String? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil)
        case error(message: String = "Shelf jammed — try again", retry: () -> Void)
        case offline(message: String = "You're offline. Your shelf still opens.")
    }

    let kind: Kind
    init(_ kind: Kind) { self.kind = kind }

    var body: some View {
        switch kind {
        case let .empty(title, message, actionTitle, action):
            VStack(spacing: 14) {
                RoundedRectangle(cornerRadius: CW.coverRadius, style: .continuous)
                    .strokeBorder(Color.line2, lineWidth: 1.5)
                    .frame(width: CW.coverM, height: CW.coverM * 1.5)
                    .overlay(Image(systemName: "plus").font(.system(size: 20)).foregroundStyle(Color.muted))
                    .accessibilityHidden(true)
                Text(title).cw(.headline).foregroundStyle(Color.ink)
                if let message {
                    Text(message).cw(.footnote).foregroundStyle(Color.muted)
                }
                if let actionTitle, let action {
                    Button(actionTitle, action: action).buttonStyle(CWButtonStyle(kind: .ink, size: .sm))
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .padding(.horizontal, CW.gutter)

        case let .error(message, retry):
            HStack(spacing: 12) {
                Text(message).cw(.callout).foregroundStyle(Color.ink)
                Spacer(minLength: 0)
                Button("Retry", action: retry).buttonStyle(CWButtonStyle(kind: .line, size: .sm))
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(Color.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

        case let .offline(message):
            HStack(spacing: 10) {
                Image(systemName: "wifi.slash").accessibilityHidden(true)
                Text(message)
            }
            .font(.geist(13, .medium, relativeTo: .footnote))
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .padding(.horizontal, CW.gutter)
            .background(Color.surface2, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
        }
    }
}
