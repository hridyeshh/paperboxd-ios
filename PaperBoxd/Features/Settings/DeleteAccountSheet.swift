import SwiftUI

/// Three-step delete-account sheet (AppSettings 08–09), mirroring the web
/// dialog (delete-account-dialog.tsx): pick exit reasons → confirm → goodbye.
/// Reasons are sent as `{reasons: string[]}` to DELETE /api/v1/users/me and
/// persisted server-side in the account_deletions audit table.
struct DeleteAccountSheet: View {
    /// Called after the goodbye step is acknowledged; wired to sign-out.
    var onDeleted: () -> Void

    @Environment(\.dismiss) private var dismiss

    private enum Step { case reason, confirm, goodbye }
    @State private var step: Step = .reason
    @State private var selectedReasons: Set<String> = []
    @State private var otherReason = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    // Same options as the web dialog, order included. Several may be picked,
    // as on the web.
    private static let reasons = [
        "I'm not using this account anymore",
        "I have privacy concerns",
        "I found a better alternative",
        "The service doesn't meet my needs",
        "I'm receiving too many notifications",
        "I want to start fresh with a new account",
        "Other",
    ]

    private static let removals = [
        "Your profile and all personal information",
        "All your books, lists, and reading data",
        "All your activities and reviews",
        "Your followers and following relationships",
    ]

    private var isFormValid: Bool {
        if selectedReasons.isEmpty { return false }
        if selectedReasons.contains("Other")
            && otherReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .reason:  reasonStep
                case .confirm: confirmStep
                case .goodbye: goodbyeStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.surface)
            .navigationTitle("Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The board's sheet bar: a soft button on the left, the title centred.
                ToolbarItem(placement: .cancellationAction) {
                    switch step {
                    case .reason: Button("Cancel") { dismiss() }
                    case .confirm: Button("Go back") { step = .reason }.disabled(isDeleting)
                    case .goodbye: EmptyView()
                    }
                }
            }
        }
        .tint(Color.ink)
        .animation(.cwInOut(CW.d2), value: step)
        .interactiveDismissDisabled(step == .goodbye || isDeleting)
        .sensoryFeedback(.warning, trigger: isDeleting) { _, new in new }
        .alert("Couldn't delete account",
               isPresented: Binding(get: { errorMessage != nil },
                                    set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - 08 Reasons

    private var reasonStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("We're sorry to see you go").cw(.title2).foregroundStyle(Color.ink)
                Text("Please let us know why you're deleting your account.")
                    .cw(.callout).foregroundStyle(Color.ink2)

                VStack(spacing: 8) {
                    ForEach(Self.reasons, id: \.self) { reasonRow($0) }
                }
                .padding(.top, 10)

                Button("Continue") { step = .confirm }
                    .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                    .disabled(!isFormValid)
                    .padding(.top, 6)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    private func reasonRow(_ reason: String) -> some View {
        let on = selectedReasons.contains(reason)
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return VStack(spacing: 8) {
            Button {
                if on {
                    selectedReasons.remove(reason)
                    if reason == "Other" { otherReason = "" }
                } else {
                    selectedReasons.insert(reason)
                }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(on ? Color.ink : Color.line2)
                        .accessibilityHidden(true)
                    Text(reason)
                        .font(.geist(15, .medium, relativeTo: .callout))
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .overlay(shape.strokeBorder(on ? Color.ink : Color.line2, lineWidth: on ? 1.5 : 1))
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])

            if reason == "Other", on {
                TextField("Please specify…", text: $otherReason)
                    .font(.geist(15, relativeTo: .callout))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color.surface2, in: RoundedRectangle(cornerRadius: CW.innerRadius, style: .continuous))
            }
        }
    }

    // MARK: - 09 Confirm

    private var confirmStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Are you sure?").cw(.title2).foregroundStyle(Color.ink)
                Text("Deleting your account will permanently remove:")
                    .cw(.callout).foregroundStyle(Color.ink2)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Self.removals, id: \.self) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.danger)
                                .accessibilityHidden(true)
                            Text(line)
                                .font(.geist(14, relativeTo: .subheadline))
                                .foregroundStyle(Color.ink)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.danger.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                Text("This action cannot be undone")
                    .font(.geist(13, .semibold, relativeTo: .footnote))
                    .foregroundStyle(Color.danger)

                // Not disabled while deleting, so the ring shows at full
                // strength; `deleteAccount` guards re-entry.
                Button("Delete my account") { Task { await deleteAccount() } }
                    .buttonStyle(CWButtonStyle(kind: .destructive, fullWidth: true, loading: isDeleting))
                Button("Go back") { step = .reason }
                    .buttonStyle(CWButtonStyle(kind: .line, fullWidth: true))
                    .disabled(isDeleting)
            }
            .padding(.horizontal, CW.gutter)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Goodbye

    private var goodbyeStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "trash")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Color.muted)
                .frame(width: 64, height: 64)
                .background(Color.surface2, in: Circle())
                .accessibilityHidden(true)
            Text("We're sorry to see you go").cw(.title2).foregroundStyle(Color.ink)
            Text("Your account has been successfully deleted. Thank you for being part of our community.")
                .cw(.callout)
                .foregroundStyle(Color.muted)
                .multilineTextAlignment(.center)
            Button("Okay", action: onDeleted)
                .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                .padding(.top, 10)
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 32)
    }

    // MARK: - Delete

    /// DELETE /api/v1/users/me with `{reasons}` — soft-deletes the account and
    /// revokes tokens server-side. Sign-out happens when the user acks goodbye.
    private func deleteAccount() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }

        let reasons = Self.reasons.filter { selectedReasons.contains($0) }.map { reason in
            reason == "Other"
                ? "Other: \(otherReason.trimmingCharacters(in: .whitespacesAndNewlines))"
                : reason
        }

        do {
            struct DeleteResponse: Decodable { let message: String? }
            let _: DeleteResponse = try await APIClient.shared.request(
                path: Endpoints.deleteMe,
                method: .delete,
                body: ["reasons": reasons],
                requiresAuth: true
            )
            step = .goodbye
        } catch let e as APIError {
            errorMessage = e.errorDescription ?? "Something went wrong. Try again."
        } catch {
            errorMessage = "Something went wrong. Try again."
        }
    }
}
