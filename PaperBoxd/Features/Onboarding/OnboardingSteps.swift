import SwiftUI

// MARK: - Step 1: Name (display name, username, optional picture)

/// AppOnboarding 01–02. The username is checked 0.4 s after typing stops; the
/// spinner, tick or cross sits inside the field and the hint line below says
/// which. Continue waits for "available".
struct UsernameStepView: View {
    @ObservedObject var viewModel: OnboardingViewModel
    @State private var showPicker = false
    @FocusState private var focused: Field?

    enum Field { case displayName, username }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(title: "Choose your name\non the shelves.",
                                 subtitle: "This is how readers will find and follow you.")
                VStack(alignment: .leading, spacing: 18) {
                    pictureRow
                    CWField("Display name", isFocused: focused == .displayName) {
                        TextField("Display name", text: $viewModel.displayName, prompt: fieldPrompt("Your name"))
                            .textContentType(.name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled(true)
                            .focused($focused, equals: .displayName)
                            .submitLabel(.next)
                            .onSubmit { focused = .username }
                            .frame(minHeight: 52)
                    }
                    usernameField
                    if let err = viewModel.errorMessage {
                        Text(err).cw(.footnote).foregroundStyle(Color.danger)
                    }
                    Text("You can change this any time.").cw(.footnote).foregroundStyle(Color.muted)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingBar(note: note, isEnabled: viewModel.availability == .available,
                          isLoading: viewModel.isSubmitting) {
                Task { await viewModel.submitUsername() }
            }
        }
        .onChange(of: viewModel.username) { _, newValue in
            viewModel.usernameChanged(newValue)
        }
        .sheet(isPresented: $showPicker) {
            ImagePicker(source: .photoLibrary) { image in
                viewModel.pickedAvatar(image)
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Picture

    private var hasPicture: Bool { viewModel.avatarImage != nil || viewModel.avatarURL != nil }

    private var pictureRow: some View {
        Button {
            focused = nil
            showPicker = true
        } label: {
            HStack(spacing: 14) {
                pictureSlot
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasPicture ? "Change picture" : "Add a picture")
                        .font(.geist(15, .semibold, relativeTo: .callout))
                        .underline(color: Color.line2)
                        .foregroundStyle(Color.ink)
                    Text("Optional · square, 400px+").cw(.footnote).foregroundStyle(Color.muted)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var pictureSlot: some View {
        Group {
            if let img = viewModel.avatarImage {
                Image(uiImage: img).resizable().scaledToFill()
            } else if let urlStr = viewModel.avatarURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Color.surface2 }
                }
            } else {
                ZStack {
                    Color.surface2
                    Image(systemName: "camera").font(.system(size: 20)).foregroundStyle(Color.muted)
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(Circle())
        .overlay {
            if viewModel.isUploadingAvatar {
                ZStack {
                    Circle().fill(Color.ink.opacity(0.45))
                    PBSpinner(tint: .onInk)
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Username

    private var usernameField: some View {
        let (hint, tone, error) = hintLine
        return CWField("Username", hint: hint, hintTone: tone, error: error, isFocused: focused == .username) {
            HStack(spacing: 4) {
                Text("@").foregroundStyle(Color.muted)
                TextField("Username", text: $viewModel.username, prompt: fieldPrompt("yourname"))
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                    .textContentType(.username)
                    .focused($focused, equals: .username)
                    .submitLabel(.done)
                    .frame(minHeight: 52)
                availabilityIcon
            }
        }
    }

    /// (hint, hint tone, error): the rule while idle or checking, an ink
    /// "available", a danger line for taken / invalid / no answer.
    private var hintLine: (String?, Color, String?) {
        let name = viewModel.username
        switch viewModel.availability {
        case .idle, .checking:     return ("Letters, numbers, _ or -", .muted, nil)
        case .available:           return ("@\(name) is available", .ink, nil)
        case .taken(let reason):   return (nil, .muted, reason ?? "@\(name) is taken")
        case .error(let msg):      return (nil, .muted, msg)
        }
    }

    private var note: String {
        let name = viewModel.username
        switch viewModel.availability {
        case .idle:      return ""
        case .checking:  return "Checking @\(name)…"
        case .available: return "@\(name) is available"
        case .taken:     return "Pick another name"
        case .error(let msg): return msg
        }
    }

    @ViewBuilder
    private var availabilityIcon: some View {
        switch viewModel.availability {
        case .idle:
            EmptyView()
        case .checking:
            PBSpinner()
        case .available:
            Image(systemName: "checkmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ink)
                .accessibilityHidden(true)
        case .taken, .error:
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.danger)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Step 2: Genres

/// AppOnboarding 03: all fifteen genres as chips, as on the web (it replaced
/// the swipe deck). Tap to add; the shelf counts up; Continue at three.
struct GenresStepView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    var body: some View {
        let count = viewModel.selectedGenres.count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(title: "What do you usually read?",
                                 subtitle: "Pick at least 3. It tunes your home, not your identity.")
                VStack(alignment: .leading, spacing: 18) {
                    WrappedFlowRow(spacing: 8) {
                        ForEach(Genre.all) { chip($0) }
                    }
                    shelf(count)
                }
            }
            .padding(.horizontal, CW.gutter)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingBar(note: "\(count) picked · 3 or more", isEnabled: count >= 3) {
                viewModel.continueFromGenres()
            }
        }
        .sensoryFeedback(.selection, trigger: count)
        // ponytail: the edge swipe back is hand-rolled; the pages aren't a NavigationStack.
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { v in
                if v.startLocation.x < 28, v.translation.width > 80 { viewModel.back() }
            }
        )
        .task { await CatClipStore.shared.preload(["CatPlayFrames"]) }
    }

    private func chip(_ genre: Genre) -> some View {
        let on = viewModel.selectedGenres.contains(genre.id)
        return Button { viewModel.toggleGenre(genre.id) } label: {
            HStack(spacing: 6) {
                if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)) }
                Text(genre.label)
            }
            .font(.geist(15, .medium, relativeTo: .callout))
            .foregroundStyle(on ? Color.onInk : Color.ink)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(on ? Color.ink : Color.clear, in: Capsule())
            .overlay { if !on { Capsule().strokeBorder(Color.line2, lineWidth: 1) } }
            .contentShape(Capsule())
        }
        .buttonStyle(ScaleButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .animation(.cwOut(CW.d1), value: on)
    }

    /// A slot per pick (three to start, up to eight), filled in ink.
    private func shelf(_ count: Int) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(0..<min(max(3, count), 8), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(i < count ? Color.ink : Color.clear)
                        .overlay {
                            if i >= count {
                                RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(Color.line2, lineWidth: 1.5)
                            }
                        }
                        .frame(width: 24, height: 36)
                }
            }
            .animation(.cwOut(CW.d2), value: count)
            Text("Your shelf · \(count) picked").cw(.label).foregroundStyle(Color.ink)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your shelf, \(count) picked")
    }
}
