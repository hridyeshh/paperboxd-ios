import SwiftUI

/// Filter / phrase chip: 36 tall. Off = Line 2 outline, on = ink with OnInk
/// text, soft = surface 2. The tap area pads out to 44.
struct CWChip: View {
    let title: String
    var isOn = false
    var soft = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.geist(14, .medium, relativeTo: .subheadline))
                .foregroundStyle(isOn ? Color.onInk : Color.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(isOn ? Color.ink : (soft ? Color.surface2 : Color.clear), in: Capsule())
                .overlay { if !isOn && !soft { Capsule().strokeBorder(Color.line2, lineWidth: 1) } }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.cwOut(CW.d1), value: isOn)
    }
}

/// Shelf status and small labels ("Reading now", "Private"): 24 tall, 12/600.
struct StatusPill: View {
    let text: String
    var systemImage: String? = nil
    var ink = false

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 10, weight: .semibold)) }
            Text(text)
        }
        .font(.geist(12, .semibold, relativeTo: .caption))
        .foregroundStyle(ink ? Color.onInk : Color.ink)
        .padding(.horizontal, 9)
        .frame(minHeight: 24)
        .background(ink ? Color.ink : Color.surface2, in: Capsule())
    }
}

/// Unread / request count: ink, mono 11/600, "99+" past 99.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.geistMono(11, .semibold, relativeTo: .caption2))
            .monospacedDigit()
            .foregroundStyle(Color.onInk)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Color.ink, in: Capsule())
            .accessibilityLabel("\(count) new")
    }
}

/// Reading streak. The only place Ember appears.
struct StreakChip: View {
    let days: Int

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 14))
                .foregroundStyle(Color.ember)
            Text("\(days)")
                .font(.geistMono(14, .semibold, relativeTo: .subheadline))
                .monospacedDigit()
                .foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 32)
        .background(Color.surface2, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(days) day streak")
    }
}

/// Level with a 24 pt progress ring (ink on surface 3) carrying the number.
struct LevelChip: View {
    let level: Int
    /// Progress to the next level, 0…1.
    var progress: Double = 0
    /// Defaults to "Level N"; the profile adds the tier name.
    var title: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.surface3, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(max(progress, 0), 1))
                    .stroke(Color.ink, lineWidth: 3)
                    .rotationEffect(.degrees(-90))
                Text("\(level)").font(.geistMono(10, .semibold)).monospacedDigit()
            }
            .frame(width: 21, height: 21)
            .padding(1.5)
            Text(title ?? "Level \(level)").font(.geist(14, .semibold, relativeTo: .subheadline))
        }
        .foregroundStyle(Color.ink)
        .padding(.leading, 4)
        .padding(.trailing, 12)
        .frame(minHeight: 32)
        .background(Color.surface2, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(level), \(Int(progress * 100)) percent to the next")
    }
}
