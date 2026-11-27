import SwiftUI

/// The profile's top (AppProfile 01, 07–10): XP-ring avatar (own only), name,
/// @handle, bio, mono stats, streak and level chips (own), then the buttons.
struct ProfileHeaderView: View {
    let profile: UserProfile
    var booksCount: Int? = nil
    let isOwnProfile: Bool
    let isFollowLoading: Bool
    let streak: Int?
    /// Drives the avatar's XP ring and the level chip. Nil → plain avatar.
    var progress: ReaderProgress? = nil
    /// Board 10: only the name and Unblock are left.
    var isBlocked = false
    let onFollow: () -> Void
    let onEdit: () -> Void
    let onFollowers: () -> Void
    let onFollowing: () -> Void
    var onShare: () -> Void = {}
    var onMessage: () -> Void = {}
    var onUnblock: () -> Void = {}
    var onLevel: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                XPRingAvatar(avatarURL: profile.avatarURL, progress: progress, name: profile.displayName, onTap: onLevel)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.displayName)
                        .cw(.title2)
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(handleLine).cw(.footnote).foregroundStyle(Color.muted)
                }
            }

            if !isBlocked {
                if let bio = profile.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.geist(15, relativeTo: .callout))
                        .lineSpacing(6)
                        .foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) { stats }
                    VStack(alignment: .leading, spacing: 8) { stats }
                }
                if isOwnProfile { chips }
            }

            buttons
        }
        .padding(.horizontal, CW.gutter)
    }

    private var handleLine: String {
        profile.pronouns.isEmpty ? "@\(profile.username)" : "@\(profile.username) · \(profile.pronouns.joined(separator: "/"))"
    }

    // MARK: - Stats

    @ViewBuilder private var stats: some View {
        stat(booksCount ?? profile.booksReadCount, "books", action: nil)
        stat(profile.followersCount, "followers", action: onFollowers)
        stat(profile.followingCount, "following", action: onFollowing)
    }

    @ViewBuilder
    private func stat(_ value: Int, _ label: String, action: (() -> Void)?) -> some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            Text(value.formatted())
                .font(.geistMono(17, .semibold, relativeTo: .headline))
                .monospacedDigit()
                .foregroundStyle(Color.ink)
            Text(label).font(.geist(13, relativeTo: .footnote)).foregroundStyle(Color.muted)
        }
        .accessibilityElement(children: .combine)
        if let action {
            Button(action: action) { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
        } else {
            content
        }
    }

    // MARK: - Chips

    @ViewBuilder private var chips: some View {
        let showStreak = (streak ?? 0) > 0
        if showStreak || progress != nil {
            HStack(spacing: 8) {
                if let streak, showStreak { StreakChip(days: streak) }
                if let progress {
                    Button(action: onLevel) {
                        LevelChip(level: progress.level, progress: progress.ringFill,
                                  title: "Level \(progress.level) · \(progress.name)")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows level details")
                }
            }
        }
    }

    // MARK: - Buttons

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 8) {
            if isOwnProfile {
                Button("Edit profile", action: onEdit)
                    .buttonStyle(CWButtonStyle(kind: .line, size: .md, fullWidth: true))
                Button(action: onShare) { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(CWButtonStyle(kind: .line, size: .md, icon: true))
                    .accessibilityLabel("Share profile")
            } else if isBlocked {
                Button("Unblock", action: onUnblock)
                    .buttonStyle(CWButtonStyle(kind: .line, size: .md, fullWidth: true))
            } else {
                let following = profile.isFollowing ?? false
                let requested = profile.hasRequested ?? false
                Button(action: onFollow) {
                    if following {
                        Label("Following", systemImage: "checkmark")
                    } else {
                        Text(requested ? "Requested" : "Follow")
                    }
                }
                .buttonStyle(CWButtonStyle(kind: following || requested ? .line : .ink, size: .md,
                                           fullWidth: true, loading: isFollowLoading))
                Button("Message", action: onMessage)
                    .buttonStyle(CWButtonStyle(kind: .line, size: .md, fullWidth: true))
                    .disabled(profile.canView == false)
            }
        }
    }
}
