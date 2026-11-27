import SwiftUI

// MARK: - Avatar with XP ring

/// The profile avatar, 80 pt, with the XP ring (ink on a line track) when the
/// reader's progress is known. With progress, a tap opens the level sheet.
struct XPRingAvatar: View {
    let avatarURL: String?
    /// `nil` while the stats request is in flight, or on someone else's
    /// profile. Then: plain avatar, no ring, no tap.
    let progress: ReaderProgress?
    var name: String = ""
    var onTap: (() -> Void)?

    var body: some View {
        let face = AvatarView(url: avatarURL, size: 80, name: name, progress: progress?.ringFill)
        if let progress, let onTap {
            Button(action: onTap) { face }
                .buttonStyle(.plain)
                .accessibilityLabel("Level \(progress.level), \(progress.name), \(progress.totalXP.formatted()) XP, "
                                    + "\(progress.xpToNext.formatted()) to level \(progress.level + 1)")
                .accessibilityHint("Shows level details")
        } else {
            face.accessibilityLabel("Profile photo")
        }
    }
}

// MARK: - Level sheet

/// AppProfileSheets 01, "the reading order": ring and XP, the seven named
/// tiers, and what each action is worth (the app's `XPAction` table, which
/// matches xp_service.go).
struct ProfileLevelSheet: View {
    let progress: ReaderProgress
    /// Someone else's level: keep the ring and tiers, drop the "to go" figures
    /// and the earn table — neither is actionable for a viewer.
    var isOwnProfile: Bool = true

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BookSheetHeader(title: "Level \(progress.level) · The reading order", done: "Done") { dismiss() }
            ScrollView {
                VStack(spacing: 0) {
                    summary
                    tiers.padding(.top, 16)
                    if isOwnProfile { earn.padding(.top, 18) }
                }
                .padding(.bottom, 32)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    private var summary: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.surface3, lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress.ringFill)
                    .stroke(Color.ink, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(progress.level)")
                    .font(.geistMono(34, .semibold, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
            }
            .frame(width: 96, height: 96)
            .padding(4)
            .accessibilityHidden(true)

            Text(progress.name).cw(.title2).foregroundStyle(Color.ink)
            Text("\(progress.totalXP.formatted()) XP")
                .font(.geistMono(15, relativeTo: .callout))
                .monospacedDigit()
                .foregroundStyle(Color.ink)
            if isOwnProfile {
                ProgressView(value: progress.ringFill).tint(Color.ink).padding(.top, 6)
                HStack {
                    Text("Level \(progress.level)")
                    Spacer()
                    Text("\(progress.xpToNext.formatted()) to level \(progress.level + 1)")
                }
                .cw(.label)
                .foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }

    private var tiers: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ReaderProgress.tiers, id: \.level) { tier in
                        let on = isCurrent(tier.level)
                        Text("\(tier.name) · \(tier.level)")
                            .font(.geist(12, .medium, relativeTo: .caption))
                            .foregroundStyle(on ? Color.onInk : Color.muted)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 28)
                            .background { if on { Capsule().fill(Color.ink) } }
                            .overlay { if !on { Capsule().strokeBorder(Color.line2, lineWidth: 1) } }
                            .id(tier.level)
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, CW.gutter)
            }
            .onAppear {
                if let current = ReaderProgress.tiers.last(where: { $0.level <= progress.level }) {
                    proxy.scrollTo(current.level, anchor: .center)
                }
            }
        }
    }

    /// "Current" is the tier the level falls inside — level 13 is a Bibliophile
    /// though the tier starts at 11.
    private func isCurrent(_ level: Int) -> Bool {
        let next = ReaderProgress.tiers.first { $0.level > level }?.level ?? Int.max
        return progress.level >= level && progress.level < next
    }

    private var earn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How to earn XP").cw(.label).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(XPAction.all.enumerated()), id: \.offset) { idx, action in
                    HStack {
                        Text(action.label).cw(.callout).foregroundStyle(Color.ink)
                        Spacer()
                        Text("+\(action.xp)")
                            .font(.geistMono(14, .semibold, relativeTo: .subheadline))
                            .monospacedDigit()
                            .foregroundStyle(Color.ink)
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) {
                        if idx < XPAction.all.count - 1 { Rectangle().fill(Color.line).frame(height: 1) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("\(XPAction.dailyCap) XP a day max — streak and referral bonuses are exempt")
                .cw(.footnote)
                .foregroundStyle(Color.muted)
        }
        .padding(.horizontal, CW.gutter)
    }
}
