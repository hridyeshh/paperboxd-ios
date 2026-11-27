import SwiftUI
import Observation

// Shell chrome shared by every tab: the dock's state (hidden on pushed full
// screens, minimized on scroll, Explore's field), the shell actions, the toast.

/// The canvas dock's shared state. Lives in `MainTabView`, read through the
/// environment. Environment (not preferences) because it has to reach across
/// the tabs' NavigationStacks.
@Observable final class DockModel {
    /// Pushed full screens on show (Book, a chat). Any one hides the dock.
    var hiders: Set<UUID> = []
    /// A tab root scrolled down: the bar folds to the active tab, Pip leaves.
    var minimized = false
    /// Explore's search field sits in the dock; `SearchView` mirrors it.
    var query = ""
    var searchFocused = false
    /// Bumped by Return in the field.
    var submits = 0

    var hidden: Bool { !hiders.isEmpty }
}

/// A shell action handed down the tree. Always equal: it only writes the
/// shell's own state, so a fresh closure never needs to re-render its readers.
struct ShellAction<Value>: Equatable {
    let run: (Value) -> Void
    func callAsFunction(_ value: Value) { run(value) }
    static func == (_: Self, _: Self) -> Bool { true }
}

extension EnvironmentValues {
    /// Switches the main tab: Home's "Find a book", Leaderboard's "Find readers".
    @Entry var selectTab = ShellAction<DockTab> { _ in }
    /// Opens Ask Jazy, with words already on the label when given (Explore's
    /// "Describe it instead").
    @Entry var openJazy = ShellAction<String> { _ in }
    /// The tab's namespace for the cover → Book zoom (set by `BookZoomScope`).
    @Entry var bookZoom: Namespace.ID? = nil
}

/// One zoom namespace per tab root, so the same book in two tabs can't collide.
struct BookZoomScope<Content: View>: View {
    @ViewBuilder let content: Content
    @Namespace private var zoom
    var body: some View { content.environment(\.bookZoom, zoom) }
}

extension View {
    /// On a cover that pushes a Book: the zoom starts from here.
    func bookZoomSource(_ id: String) -> some View { modifier(BookZoomSource(id: id)) }
    /// On the pushed `BookDetailView`: zooms out of the matching cover.
    func bookZoomDestination(_ id: String) -> some View { modifier(BookZoomDestination(id: id)) }
}

private struct BookZoomSource: ViewModifier {
    let id: String
    @Environment(\.bookZoom) private var ns
    func body(content: Content) -> some View {
        if let ns { content.matchedTransitionSource(id: id, in: ns) } else { content }
    }
}

private struct BookZoomDestination: ViewModifier {
    let id: String
    @Environment(\.bookZoom) private var ns
    func body(content: Content) -> some View {
        if let ns { content.navigationTransition(.zoom(sourceID: id, in: ns)) } else { content }
    }
}

extension View {
    /// On a pushed full screen (Book, a chat): hides the dock and Pip while shown.
    func hidesBottomDock() -> some View { modifier(DockHider()) }

    /// On a tab root's ScrollView: scrolling down folds the dock to the active
    /// tab and sends Pip away; scrolling up brings both back.
    func minimizesDockOnScroll() -> some View { modifier(DockScrollMinimize()) }

    /// A one-line confirmation in an ink capsule above the dock. Rises in
    /// d3, leaves after 4 s or on a swipe down; set the binding to show it.
    // ponytail: message only; add an action slot (Undo) when a screen needs one.
    func cwToast(_ message: Binding<String?>) -> some View { modifier(CWToast(message: message)) }
}

private struct DockHider: ViewModifier {
    @Environment(DockModel.self) private var dock: DockModel?
    @State private var id = UUID()

    // A set, not a counter: a doubled onAppear can't leave the dock hidden.
    func body(content: Content) -> some View {
        content
            .onAppear { dock?.hiders.insert(id) }
            .onDisappear { dock?.hiders.remove(id) }
    }
}

private struct DockScrollMinimize: ViewModifier {
    @Environment(DockModel.self) private var dock: DockModel?

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentOffset.y + $0.contentInsets.top
            } action: { old, new in
                guard let dock else { return }
                // ponytail: 4 pt dead band so rubber-banding doesn't flicker the dock.
                let min: Bool
                if new <= 40 || new < old - 4 { min = false } else if new > old + 4 { min = true } else { return }
                if dock.minimized != min { dock.minimized = min }
            }
    }
}

private struct CWToast: ViewModifier {
    @Binding var message: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let text = message {
                    Text(text)
                        .font(.geist(14, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Color.onInk)
                        .lineLimit(2)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 48)
                        .background(Color.ink, in: Capsule())
                        .coverShadow(lifted: true)
                        .padding(.horizontal, CW.gutter)
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .gesture(DragGesture(minimumDistance: 8).onEnded { if $0.translation.height > 0 { message = nil } })
                        .accessibilityAddTraits(.isStaticText)
                        .task(id: text) {
                            AccessibilityNotification.Announcement(text).post()
                            try? await Task.sleep(for: .seconds(4))
                            if !Task.isCancelled, message == text { message = nil }
                        }
                }
            }
            .animation(.cwOut(CW.d3), value: message)
    }
}
