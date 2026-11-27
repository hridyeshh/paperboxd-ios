import SwiftUI

/// A reader result: avatar, name, @username · books, and Follow in place
/// (Following, or Requested for a private reader).
struct UserSearchResultRow: View {
    let user: UserProfile
    var isMe = false
    var busy = false
    var onFollow: () -> Void = { }

    var body: some View {
        HStack(spacing: 14) {
            AvatarView(url: user.avatarURL, size: 40, name: user.displayName)

            VStack(alignment: .leading, spacing: 3) {
                Text(user.displayName)
                    .font(.geist(16, .semibold, relativeTo: .body))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                (Text("@\(user.username) · ") + Text("\(user.booksReadCount)").font(.geistMono(13, relativeTo: .footnote)) + Text(" books"))
                    .cw(.footnote)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isMe {
                let on = (user.isFollowing ?? false) || (user.hasRequested ?? false)
                Button(user.isFollowing == true ? "Following" : (user.hasRequested == true ? "Requested" : "Follow"), action: onFollow)
                    .buttonStyle(CWButtonStyle(kind: on ? .line : .ink, size: .sm, loading: busy))
                    .disabled(busy)
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
