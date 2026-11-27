import SwiftUI

/// One-shot sheet shown over Home right after onboarding finishes.
/// Local-only preference (no backend field yet) — just paces recommendation
/// copy client-side, so it's a plain UserDefaults write, not a network call.
enum ReadingTempo: String, CaseIterable {
    case casual, regular, voracious

    var title: String {
        switch self {
        case .casual: return "Casual"
        case .regular: return "Regular"
        case .voracious: return "Voracious"
        }
    }

    var subtitle: String {
        switch self {
        case .casual: return "0–2 books / month"
        case .regular: return "3–4 books / month"
        case .voracious: return "5+ books / month"
        }
    }

    static let storageKey = "pb_reading_tempo"

    static var stored: ReadingTempo? {
        UserDefaults.standard.string(forKey: storageKey).flatMap(ReadingTempo.init(rawValue:))
    }
}

/// AppOnboarding 06: a medium sheet on surface over the first Home. Pick one,
/// then Start reading; a swipe down skips and Home stays.
struct TempoPromptView: View {
    let onDismiss: () -> Void
    @State private var selected: ReadingTempo?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Set a Tempo").cw(.title2).foregroundStyle(Color.ink)
                Text("What are your reading goals? This will help us pace recommendations.")
                    .cw(.callout)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                ForEach(ReadingTempo.allCases, id: \.self) { row($0) }
                Button("Start reading", action: finish)
                    .buttonStyle(CWButtonStyle(fullWidth: true))
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sensoryFeedback(.selection, trigger: selected)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
    }

    private func row(_ tempo: ReadingTempo) -> some View {
        let on = selected == tempo
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return Button { selected = tempo } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().strokeBorder(on ? Color.ink : Color.line2, lineWidth: 1.5)
                    if on { Circle().fill(Color.ink).frame(width: 11, height: 11) }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tempo.title).font(.geist(16, .semibold, relativeTo: .body)).foregroundStyle(Color.ink)
                    Text(tempo.subtitle).cw(.footnote).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .overlay(shape.strokeBorder(on ? Color.ink : Color.line2, lineWidth: on ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .animation(.cwOut(CW.d1), value: on)
    }

    private func finish() {
        if let selected {
            UserDefaults.standard.set(selected.rawValue, forKey: ReadingTempo.storageKey)
        }
        onDismiss()
    }
}
