import SwiftUI

/// AppProfileSheets 04: report a profile. One of the moderation reasons, then
/// Report. Reports are private.
struct ReportUserSheet: View {
    let username: String
    let onReport: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What's wrong with @\(username)'s profile? Reports are private.")
                        .cw(.callout)
                        .foregroundStyle(Color.ink2)
                        .padding(.bottom, 4)
                    ForEach(ModerationService.reportReasons, id: \.self) { option($0) }
                }
                .padding(.horizontal, CW.gutter)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .background(Color.surface)
            .navigationTitle("Report user")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Report") {
                        if let reason { onReport(reason) }
                        dismiss()
                    }
                    .disabled(reason == nil)
                }
            }
        }
        .tint(Color.ink)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.surface)
    }

    private func option(_ text: String) -> some View {
        let on = reason == text
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return Button { reason = text } label: {
            HStack(spacing: 14) {
                Circle()
                    .strokeBorder(on ? Color.ink : Color.line2, lineWidth: 1.5)
                    .overlay { if on { Circle().fill(Color.ink).padding(5.5) } }
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(text).font(.geist(16, .medium, relativeTo: .body)).foregroundStyle(Color.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .overlay(shape.strokeBorder(on ? Color.ink : Color.line2, lineWidth: on ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on)
    }
}
