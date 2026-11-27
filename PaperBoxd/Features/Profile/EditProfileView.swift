import SwiftUI
import PhotosUI
import Combine

/// Edit profile (AppEditProfile 01–05), a large sheet from Profile. The banner
/// and photo sit on top and are edited in place (PhotosPicker, then the dark
/// crop stage). Below them: Name, Username, Bio, Pronouns + Link, and Personal
/// (gender, birthday). Picked images upload on Save, so Cancel can still
/// discard everything.
struct EditProfileView: View {
    @StateObject private var vm: EditProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Called after a successful save so the profile screen can refresh.
    let onSaved: () -> Void

    @State private var bannerItem: PhotosPickerItem?
    @State private var avatarItem: PhotosPickerItem?
    @State private var cropTarget: CropTarget?
    @State private var confirmDiscard = false
    @State private var customGender = false
    @State private var saved = 0
    @FocusState private var focus: Field?

    private enum Field { case name, username, bio, link, gender }

    private static let genderOptions = [
        "Female", "Male", "Non-binary", "Transgender", "Intersex", "Prefer not to say", "Custom",
    ]
    static let pronounOptions = ["He", "Him", "His", "She", "Her", "They", "Them", "Theirs"]

    init(profile: UserProfile, onSaved: @escaping () -> Void) {
        _vm = StateObject(wrappedValue: EditProfileViewModel(profile: profile))
        self.onSaved = onSaved
        _customGender = State(initialValue: {
            let g = profile.gender ?? ""
            return !g.isEmpty && !EditProfileView.genderOptions.contains(g)
        }())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    media
                    form
                        .padding(.horizontal, CW.gutter)
                        .padding(.top, 16)
                        .opacity(vm.isSaving ? 0.5 : 1)
                        .disabled(vm.isSaving)
                }
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.paper)
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if vm.hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                    .disabled(vm.isSaving)
                    .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                        Button("Discard changes", role: .destructive) { dismiss() }
                        Button("Keep editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            guard await vm.save() else { return }
                            saved += 1
                            onSaved()
                            dismiss()
                        }
                    } label: {
                        if vm.isSaving { ProgressView().tint(Color.onInk) } else { Text("Save") }
                    }
                    .modifier(InkBarButton())
                    .disabled(!vm.canSave)
                    .accessibilityLabel(vm.isSaving ? "Saving" : "Save")
                }
            }
        }
        .tint(Color.ink)
        .interactiveDismissDisabled(vm.hasChanges || vm.isSaving)
        .sensoryFeedback(.impact(weight: .light), trigger: saved)
        .onChange(of: bannerItem) { _, item in load(item, as: .banner) }
        .onChange(of: avatarItem) { _, item in load(item, as: .avatar) }
        .fullScreenCover(item: $cropTarget) { target in
            ImageCropper(image: target.image, round: target.kind == .avatar,
                         output: target.kind == .avatar ? CGSize(width: 400, height: 400) : CGSize(width: 1500, height: 500)) { cropped in
                switch target.kind {
                case .avatar: vm.pendingAvatar = cropped; vm.photoError = nil
                case .banner: vm.pendingBanner = cropped; vm.bannerError = nil
                }
            }
        }
    }

    /// Hands a picked photo to the crop stage, then clears the picker so the
    /// same photo can be picked again.
    private func load(_ item: PhotosPickerItem?, as kind: CropTarget.Kind) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                cropTarget = CropTarget(kind: kind, image: image.forCropping())
            } else if kind == .avatar {
                vm.photoError = "Couldn't open that photo."
            } else {
                vm.bannerError = "Couldn't open that photo."
            }
            bannerItem = nil
            avatarItem = nil
        }
    }

    // MARK: - Banner and photo

    private var media: some View {
        // PhotosPicker's label isn't main-actor, so read the model first.
        let banner = vm.pendingBanner, bannerURL = vm.bannerURL.flatMap(URL.init(string:))
        let avatar = vm.pendingAvatar, avatarURL = vm.avatarURL, name = vm.name
        return VStack(alignment: .leading, spacing: 8) {
            PhotosPicker(selection: $bannerItem, matching: .images) {
                Color.surface3
                    .frame(height: 118)
                    .overlay {
                        if let img = banner {
                            Image(uiImage: img).resizable().scaledToFill()
                        } else if let url = bannerURL {
                            AsyncImage(url: url) { $0.image?.resizable().scaledToFill() }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.ink)
                            .frame(width: 36, height: 36)
                            .cwGlassCircle()
                            .padding(10)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change banner")
            .padding(.horizontal, CW.gutter)

            PhotosPicker(selection: $avatarItem, matching: .images) {
                Group {
                    if let img = avatar {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 80, height: 80)
                            .clipShape(Circle())
                    } else {
                        AvatarView(url: avatarURL, size: 80, name: name)
                    }
                }
                .padding(4)
                .background(Color.paper, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.onInk)
                        .frame(width: 30, height: 30)
                        .background(Color.ink, in: Circle())
                        .overlay(Circle().stroke(Color.paper, lineWidth: 3))
                        .offset(x: 2, y: 2)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change photo")
            .padding(.top, -52) // 44 pt over the banner, less the 8 pt stack gap
            .padding(.leading, CW.gutter + 14)

            ForEach([vm.bannerError, vm.photoError].compactMap { $0 }, id: \.self) { line in
                Text(line)
                    .cw(.footnote)
                    .foregroundStyle(Color.danger)
                    .padding(.horizontal, CW.gutter)
            }
        }
    }

    // MARK: - Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            CWField("Name", isFocused: focus == .name) {
                TextField("", text: $vm.name, prompt: fieldPrompt("Your name"))
                    .textContentType(.name)
                    .focused($focus, equals: .name)
            }

            CWField(label: "Username", hint: usernameHint.text, hintTone: usernameHint.tone,
                    error: vm.usernameError, isFocused: focus == .username) {
                if vm.usernameState == .checking { PBSpinner(size: 13) }
            } box: {
                HStack(spacing: 1) {
                    Text("@").foregroundStyle(Color.muted)
                    TextField("", text: $vm.username, prompt: fieldPrompt("Unique handle"))
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .username)
                        .onChange(of: vm.username) { _, _ in vm.onUsernameChange() }
                }
            }

            VStack(alignment: .trailing, spacing: 6) {
                CWField("Bio", isFocused: focus == .bio) {
                    TextField("", text: $vm.bio, prompt: fieldPrompt("A line about you"), axis: .vertical)
                        .lineLimit(3...8)
                        .frame(minHeight: 56, alignment: .top)
                        .padding(.vertical, 14)
                        .focused($focus, equals: .bio)
                }
                Text("\(vm.bio.count)/160")
                    .font(.geistMono(12, .medium, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(vm.bio.count > 160 ? Color.danger : Color.muted)
            }

            // Two up, as drawn; stacked at accessibility sizes.
            let pair = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            pair {
                CWField("Pronouns", isFocused: false) { pronounMenu }
                CWField("Link", isFocused: focus == .link) {
                    TextField("", text: $vm.links, prompt: fieldPrompt("https://…"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .link)
                }
            }

            Text("Personal")
                .cw(.label)
                .foregroundStyle(Color.muted)
                .padding(.top, 18)

            CWField("Gender", isFocused: false) { genderMenu }
            if customGender {
                CWField("Your gender", isFocused: focus == .gender) {
                    TextField("", text: $vm.gender, prompt: fieldPrompt("Enter gender"))
                        .focused($focus, equals: .gender)
                }
            }
            CWField("Birthday", isFocused: false) { birthdayBox }

            if let err = vm.errorMessage {
                Text(err)
                    .cw(.footnote)
                    .foregroundStyle(Color.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Username

    private var usernameHint: (text: String, tone: Color) {
        let name = vm.username.lowercased().trimmingCharacters(in: .whitespaces)
        switch vm.usernameState {
        case .checking: return ("Checking @\(name)…", .muted)
        case .available: return ("@\(name) is available", .ink)
        default: return ("Unique handle", .muted)
        }
    }

    // MARK: - Pronouns (up to two)

    private var pronounMenu: some View {
        Menu {
            ForEach(Self.pronounOptions, id: \.self) { opt in
                let selected = vm.pronouns.contains(opt)
                Toggle(opt, isOn: Binding(get: { selected }, set: { _ in togglePronoun(opt) }))
                    .disabled(!selected && vm.pronouns.count >= 2)
            }
        } label: {
            menuLabel(vm.pronouns.isEmpty ? "Select" : vm.pronouns.joined(separator: " / "),
                      placeholder: vm.pronouns.isEmpty)
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel("Pronouns, up to two")
    }

    private func togglePronoun(_ opt: String) {
        if let i = vm.pronouns.firstIndex(of: opt) {
            vm.pronouns.remove(at: i)
        } else if vm.pronouns.count < 2 {
            vm.pronouns.append(opt)
        }
    }

    // MARK: - Gender

    private var genderMenu: some View {
        Menu {
            ForEach(Self.genderOptions, id: \.self) { opt in
                Button(opt) { selectGender(opt) }
            }
        } label: {
            menuLabel(genderDisplay, placeholder: vm.gender.isEmpty && !customGender)
        }
    }

    private var genderDisplay: String {
        if customGender { return "Custom" }
        return vm.gender.isEmpty ? "Select gender" : vm.gender
    }

    private func selectGender(_ option: String) {
        if option == "Custom" {
            customGender = true
            if Self.genderOptions.contains(vm.gender) { vm.gender = "" }
            focus = .gender
        } else {
            customGender = false
            vm.gender = option
        }
    }

    private func menuLabel(_ text: String, placeholder: Bool) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .foregroundStyle(placeholder ? Color.muted : Color.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .contentShape(Rectangle())
    }

    // MARK: - Birthday

    private var birthdayBinding: Binding<Date> {
        Binding(
            get: { vm.birthdayDate ?? EditProfileViewModel.defaultBirthday },
            set: { vm.birthdayDate = $0 }
        )
    }

    @ViewBuilder
    private var birthdayBox: some View {
        HStack {
            if vm.birthdayDate != nil {
                DatePicker("Birthday", selection: birthdayBinding, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .labelsHidden()
                Spacer(minLength: 0)
                Button { vm.birthdayDate = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove birthday")
            } else {
                Button { vm.birthdayDate = EditProfileViewModel.defaultBirthday } label: {
                    Text("Add")
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add birthday")
            }
        }
    }
}

/// The board's ink Save: the system's prominent bar button, tinted ink.
private struct InkBarButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }
}

@MainActor
final class EditProfileViewModel: ObservableObject {
    enum UsernameState { case unchanged, invalid, checking, available, taken, unknown }

    @Published var name: String
    @Published var bio: String
    @Published var pronouns: [String]   // up to two of `pronounOptions`
    @Published var avatarURL: String?
    @Published var bannerURL: String?
    @Published var username: String
    @Published var birthdayDate: Date?
    @Published var gender: String
    @Published var links: String      // single URL in the UI; sent as [String]
    @Published var usernameState: UsernameState = .unchanged
    @Published var pendingAvatar: UIImage?
    @Published var pendingBanner: UIImage?
    @Published var isSaving = false
    @Published var errorMessage: String?
    @Published var photoError: String?
    @Published var bannerError: String?
    @Published private var serverUsernameError: String?

    let originalUsername: String
    private var initial: [String] = []
    private var usernameCheckTask: Task<Void, Never>?

    static let defaultBirthday = Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    init(profile: UserProfile) {
        originalUsername = profile.username
        username = profile.username
        name = profile.name
        bio = profile.bio ?? ""
        // Stored pronouns may be lowercased; match them to the menu's labels.
        pronouns = profile.pronouns.map { p in
            EditProfileView.pronounOptions.first { $0.lowercased() == p.lowercased() } ?? p
        }
        avatarURL = profile.avatarURL
        bannerURL = profile.bannerURL
        gender = profile.gender ?? ""
        links = profile.links.first ?? ""
        birthdayDate = profile.birthday.flatMap { Self.dateFormatter.date(from: $0) }
        initial = fields
    }

    /// Every editable value as text, to tell whether anything changed.
    private var fields: [String] {
        [name, username, bio, pronouns.joined(separator: ","), gender, links,
         birthdayDate.map { Self.dateFormatter.string(from: $0) } ?? ""]
    }

    var hasChanges: Bool { fields != initial || pendingAvatar != nil || pendingBanner != nil }

    /// Save waits on a bad or unchecked handle and an over-long bio.
    var canSave: Bool {
        !isSaving && bio.count <= 160 && ![.invalid, .taken, .checking].contains(usernameState)
    }

    var usernameError: String? {
        if usernameState == .invalid || usernameState == .taken { return "That username is taken or invalid." }
        return serverUsernameError
    }

    /// Debounced availability check: the shared rule first, then the server.
    func onUsernameChange() {
        usernameCheckTask?.cancel()
        serverUsernameError = nil
        let candidate = username.lowercased().trimmingCharacters(in: .whitespaces)
        guard candidate != originalUsername.lowercased() else { usernameState = .unchanged; return }
        guard Username.isValid(candidate) else { usernameState = .invalid; return }
        usernameState = .checking
        usernameCheckTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            if Task.isCancelled { return }
            let resp: CheckUsernameResponse? = try? await APIClient.shared.request(
                path: Endpoints.checkUsername(candidate),
                method: .get,
                requiresAuth: false
            )
            if Task.isCancelled { return }
            switch resp?.available {
            case true?: usernameState = .available
            case false?: usernameState = .taken
            case nil: usernameState = .unknown // no answer: let the server decide on Save
            }
        }
    }

    /// Uploads any new photo and banner, then saves the fields. A failure stops
    /// there and keeps everything, with the reason on the part that failed.
    func save() async -> Bool {
        isSaving = true; defer { isSaving = false }
        errorMessage = nil; photoError = nil; bannerError = nil; serverUsernameError = nil

        if let img = pendingAvatar {
            do {
                let updated = try await upload(img, to: Endpoints.avatarUpload, name: "avatar.jpg")
                avatarURL = updated.avatarURL
                pendingAvatar = nil
                // The dock and AppState hold their own copy of the URL.
                NotificationCenter.default.post(name: .paperboxdAvatarUpdated, object: nil,
                                                userInfo: updated.avatarURL.map { ["url": $0] })
            } catch {
                photoError = Self.message(error); return false
            }
        }
        if let img = pendingBanner {
            do {
                bannerURL = try await upload(img, to: Endpoints.bannerUpload, name: "banner.jpg").bannerURL
                pendingBanner = nil
            } catch {
                bannerError = Self.message(error); return false
            }
        }

        let trimmedUsername = username.lowercased().trimmingCharacters(in: .whitespaces)
        let usernameChanged = trimmedUsername != originalUsername.lowercased()
        let trimmedLink = links.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedGender = gender.trimmingCharacters(in: .whitespaces)
        let body = ProfileUpdateBody(
            username: usernameChanged ? trimmedUsername : nil,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            bio: bio.trimmingCharacters(in: .whitespacesAndNewlines),
            pronouns: pronouns,
            birthday: birthdayDate.map { Self.dateFormatter.string(from: $0) },
            gender: trimmedGender.isEmpty ? nil : trimmedGender,
            links: trimmedLink.isEmpty ? nil : [trimmedLink]
        )
        do {
            let _: UserProfile = try await APIClient.shared.request(
                path: Endpoints.profile(username: originalUsername),
                method: .put, body: body, requiresAuth: true
            )
            return true
        } catch {
            let msg = Self.message(error)
            // ponytail: matched on the server's wording; a field code would be exact.
            if usernameChanged && msg.localizedCaseInsensitiveContains("username") {
                serverUsernameError = msg
            } else {
                errorMessage = msg
            }
            return false
        }
    }

    private func upload(_ image: UIImage, to path: String, name: String) async throws -> UserProfile {
        guard let data = image.jpegData(compressionQuality: 0.85) else {
            throw APIError.validation(message: "Couldn't prepare that image.")
        }
        return try await APIClient.shared.upload(path: path, fileData: data, fileName: name,
                                                 mimeType: "image/jpeg", requiresAuth: true)
    }

    private static func message(_ error: Error) -> String {
        (error as? APIError)?.errorDescription ?? error.localizedDescription
    }
}

private struct ProfileUpdateBody: Encodable {
    let username: String?
    let name: String?
    let bio: String?
    let pronouns: [String]?
    let birthday: String?
    let gender: String?
    let links: [String]?
}
