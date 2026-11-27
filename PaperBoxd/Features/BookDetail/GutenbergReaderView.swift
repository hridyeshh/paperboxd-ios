import Combine
import SwiftUI
import WebKit

/// AppReader 02–04: Project Gutenberg's HTML for the book in a WKWebView,
/// restyled by an injected stylesheet (Literata or Geist, Paper · Sepia ·
/// Night). Chrome is hidden: a hairline of progress and a mono footer. Tap
/// the middle for glass bars, the edges to turn. The place is kept per book.
/// Navigation is pinned to gutenberg.org; page scripts stay off (ours run in
/// their own content world).
struct GutenbergReaderView: View {
    let title: String
    let url: URL

    @Environment(\.dismiss) private var dismiss
    @AppStorage("reader.size") private var size = 18
    @AppStorage("reader.face") private var face = ReaderFace.literata.rawValue
    @AppStorage("reader.page") private var pageRaw = ReaderPage.paper.rawValue
    @StateObject private var reader = ReaderModel()
    @State private var chrome = false
    @State private var showText = false
    @State private var scrub: Double?
    @State private var hideClock = 0

    private var page: ReaderPage { ReaderPage(rawValue: pageRaw) ?? .paper }
    private var look: ReaderLook { ReaderLook(size: size, face: ReaderFace(rawValue: face) ?? .literata, page: page) }

    var body: some View {
        ZStack {
            page.background.ignoresSafeArea()
            ReaderWebView(url: url, model: reader, look: look)
                .ignoresSafeArea(edges: .bottom)
                .opacity(reader.ready ? 1 : 0)
            if reader.failed {
                CalmState(.error { reader.reload() })
            } else if !reader.ready {
                PBSpinner(tint: page.text)
            }
        }
        .overlay(alignment: .top) { top }
        .overlay(alignment: .bottom) { bottom }
        .statusBarHidden(!chrome)
        // Scoped to this cover: Night is the reader's own, not the app's Dark.
        .preferredColorScheme(page == .night ? .dark : .light)
        .sheet(isPresented: $showText, onDismiss: { hideClock += 1 }) {
            ReaderTextSheet(size: $size, face: $face, page: $pageRaw)
        }
        .onChange(of: reader.taps) { setChrome(!chrome) }
        .onChange(of: reader.turns) { setChrome(false) }
        .task(id: hideClock) {
            guard chrome else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, !showText, scrub == nil { setChrome(false) }
        }
    }

    private func setChrome(_ on: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) { chrome = on }
        hideClock += 1
    }

    // MARK: Chrome

    @ViewBuilder
    private var top: some View {
        if chrome {
            HStack(spacing: 10) {
                chromeButton("xmark", label: "Close reader") { dismiss() }
                Text(title)
                    .font(.geist(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                Button { showText = true } label: {
                    Text("Aa").font(.geist(16, .semibold, relativeTo: .body)).foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                        .background(Color.ink.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Text settings")
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 10)
            .background(.regularMaterial)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
            .transition(.opacity)
        } else {
            Capsule().fill(page.text.opacity(0.2))
                .frame(height: 2)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Rectangle().fill(page.text.opacity(0.6)).frame(width: g.size.width * reader.progress)
                    }
                }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var bottom: some View {
        if chrome {
            VStack(spacing: 10) {
                Slider(value: Binding(get: { scrub ?? reader.progress }, set: { scrub = $0 }), in: 0...1) { editing in
                    if editing { scrub = reader.progress } else if let s = scrub {
                        reader.seek(s)
                        scrub = nil
                        hideClock += 1
                    }
                }
                .tint(Color.ink)
                .accessibilityLabel("Position in book")
                HStack {
                    chromeButton("chevron.left", label: "Previous chapter") { reader.chapter(-1); hideClock += 1 }
                    Spacer()
                    Text(reader.chapterLabel.map { "\($0) · \(reader.timeLeft)" } ?? reader.timeLeft)
                        .cw(.label).foregroundStyle(Color.ink2)
                        .monospacedDigit()
                    Spacer()
                    chromeButton("chevron.right", label: "Next chapter") { reader.chapter(1); hideClock += 1 }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 6)
            .background(.regularMaterial)
            .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
            .transition(.opacity)
        } else {
            HStack {
                Text(reader.chapterLabel ?? "\(Int((reader.progress * 100).rounded()))%")
                Spacer()
                Text(reader.timeLeft)
            }
            .font(.geistMono(11, .medium, relativeTo: .caption2))
            .tracking(0.88)
            .textCase(.uppercase)
            .monospacedDigit()
            .foregroundStyle(page.text.opacity(0.55))
            .padding(.horizontal, 26)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(page.background.ignoresSafeArea(edges: .bottom))
            .opacity(reader.ready ? 1 : 0)
        }
    }

    private func chromeButton(_ icon: String, label: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .background(Color.ink.opacity(0.06), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Settings

enum ReaderFace: String, CaseIterable { case literata, geist }

enum ReaderPage: String, CaseIterable {
    case paper, sepia, night
    var bgHex: UInt32 { switch self { case .paper: 0xF6F6F4; case .sepia: 0xF3EAD8; case .night: 0x121211 } }
    var fgHex: UInt32 { switch self { case .paper: 0x1B1B19; case .sepia: 0x3B2F22; case .night: 0xE9E7E0 } }
    var background: Color { Color(rgb: bgHex) }
    var text: Color { Color(rgb: fgHex) }
    var label: String { rawValue.capitalized }
}

/// The page's stylesheet: what the Aa sheet sets, scaled with Dynamic Type.
struct ReaderLook: Equatable {
    var size: Int
    var face: ReaderFace
    var page: ReaderPage

    var css: String {
        let px = Int(UIFontMetrics(forTextStyle: .body).scaledValue(for: CGFloat(size)).rounded())
        let fallback = face == .literata ? "Georgia,serif" : "-apple-system,sans-serif"
        return """
        html,body{background:\(hex(page.bgHex)) !important;color:\(hex(page.fgHex)) !important;-webkit-tap-highlight-color:transparent}
        body{font-family:'PBRead',\(fallback) !important;font-size:\(px)px !important;line-height:1.667 !important;margin:0 auto !important;padding:20px 26px 72px !important;max-width:38em !important;-webkit-text-size-adjust:100% !important;text-align:left !important}
        body *{font-family:inherit !important;color:inherit !important;background-color:transparent !important;line-height:inherit !important;max-width:100% !important;border-color:currentColor !important}
        p{margin:0 0 .78em !important;font-size:1em !important;text-indent:0 !important;text-align:left !important}
        h1,h2,h3,h4{font-weight:600 !important;line-height:1.25 !important;letter-spacing:-.01em !important;text-align:left !important}
        h1{font-size:1.6em !important}h2{font-size:1.44em !important;margin:1.6em 0 1em !important}h3{font-size:1.2em !important}
        a{text-decoration:underline !important;text-decoration-thickness:1px !important}
        img{height:auto !important}pre{white-space:pre-wrap !important}
        """
    }

    private func hex(_ v: UInt32) -> String { String(format: "#%06X", v) }
}

/// The face's @font-face rules with the bundled files inlined: the web view
/// runs out of process and can't see the app's registered fonts.
enum ReaderFonts {
    private static var cache: [ReaderFace: String] = [:]

    static func css(_ face: ReaderFace) -> String {
        if let hit = cache[face] { return hit }
        let files: [(String, String, Int, String)] = face == .literata
            ? [("Literata-Regular", "woff2", 400, "normal"), ("Literata-Italic", "woff2", 400, "italic"), ("Literata-SemiBold", "woff2", 600, "normal")]
            : [("Geist-Regular", "ttf", 400, "normal"), ("Geist-SemiBold", "ttf", 600, "normal")]
        let css = files.compactMap { name, ext, weight, style -> String? in
            guard let url = Bundle.main.url(forResource: name, withExtension: ext), let data = try? Data(contentsOf: url) else { return nil }
            let format = ext == "woff2" ? "woff2" : "truetype"
            return "@font-face{font-family:'PBRead';src:url(data:font/\(ext);base64,\(data.base64EncodedString())) format('\(format)');font-weight:\(weight);font-style:\(style)}"
        }.joined()
        cache[face] = css
        return css
    }
}

// MARK: - Model + web view

@MainActor
final class ReaderModel: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate, UIGestureRecognizerDelegate {
    @Published var ready = false
    @Published var failed = false
    @Published var progress = 0.0
    @Published var taps = 0
    @Published var turns = 0
    @Published private var words = 0
    @Published private var chapterIndex = 0
    @Published private var chapterCount = 0

    weak var webView: WKWebView?
    var look: ReaderLook?
    private var appliedFace: ReaderFace?
    private var placeKey = ""
    private var url: URL?

    var chapterLabel: String? { chapterCount > 0 ? "Chapter \(max(chapterIndex, 1)) of \(chapterCount)" : nil }

    /// At 250 words a minute, from where you are to the end.
    var timeLeft: String {
        let minutes = Int((Double(words) * (1 - progress) / 250).rounded(.up))
        if minutes <= 0 { return words > 0 ? "Last page" : "" }
        return minutes < 60 ? "\(minutes) min left" : "\(minutes / 60)h \(minutes % 60)m left"
    }

    func load(_ url: URL, in web: WKWebView) {
        webView = web
        self.url = url
        placeKey = "reader.place." + url.absoluteString
        web.load(URLRequest(url: url))
    }

    /// Loads the book again from its URL: a cancelled error page leaves nothing to reload.
    func reload() {
        failed = false
        if let url { webView?.load(URLRequest(url: url)) }
    }

    /// An HTTP error (Gutenberg's 503 maintenance page) is the calm error, not a book.
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 400 else { return .allow }
        failed = true
        return .cancel
    }

    func seek(_ p: Double) { run("pbSeek(\(p))") }
    func chapter(_ d: Int) { run("pbChapter(\(d))") }

    /// Pushes the stylesheet (fonts only when the face changed).
    func apply(_ look: ReaderLook) {
        self.look = look
        guard ready else { return }
        var js = "pbLook(\(Self.quoted(look.css)));"
        if appliedFace != look.face {
            js += "pbFonts(\(Self.quoted(ReaderFonts.css(look.face))));"
            appliedFace = look.face
        }
        run(js)
    }

    private func run(_ js: String) {
        webView?.evaluateJavaScript(js, in: nil, in: .defaultClient) { _ in }
    }

    private static func quoted(_ s: String) -> String {
        (try? JSONEncoder().encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }

    // Messages from the page script.
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["k"] as? String else { return }
        switch kind {
        case "ready":
            appliedFace = nil
            ready = true
            if let look { apply(look) }
            let place = UserDefaults.standard.double(forKey: placeKey)
            run("requestAnimationFrame(function(){ pbSeek(\(place)); });")
        case "s":
            progress = body["p"] as? Double ?? progress
            words = body["w"] as? Int ?? words
            chapterIndex = body["c"] as? Int ?? chapterIndex
            chapterCount = body["n"] as? Int ?? chapterCount
            UserDefaults.standard.set(progress, forKey: placeKey)
        case "tap": taps += 1
        case "turn": turns += 1
        default: break
        }
    }

    // Taps go to the page script, which skips links and picks the zone.
    @objc func tapped(_ g: UITapGestureRecognizer) {
        guard let web = webView else { return }
        let p = g.location(in: web)
        run("pbTap(\(p.x), \(p.y - web.scrollView.adjustedContentInset.top))")
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        let host = action.request.url?.host ?? ""
        return host == "www.gutenberg.org" || host == "gutenberg.org" ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { ready = false }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed = true }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed = true }
}

private struct ReaderWebView: UIViewRepresentable {
    let url: URL
    let model: ReaderModel
    let look: ReaderLook

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.userContentController.add(model, contentWorld: .defaultClient, name: "pb")
        config.userContentController.addUserScript(WKUserScript(source: ReaderScript.source, injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: true, in: .defaultClient))
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.navigationDelegate = model
        let tap = UITapGestureRecognizer(target: model, action: #selector(ReaderModel.tapped(_:)))
        tap.delegate = model
        web.addGestureRecognizer(tap)
        model.look = look
        model.load(url, in: web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        if model.look != look { model.apply(look) }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: ()) {
        web.configuration.userContentController.removeAllScriptMessageHandlers()
    }
}

/// Runs in the client world after each page load: holds the two style
/// elements, reports progress and chapters, turns pages, seeks.
private enum ReaderScript {
    static let source = #"""
    (function(){
    if (window.__pb) return; window.__pb = true;
    var post = function(m){ window.webkit.messageHandlers.pb.postMessage(m); };
    if (!document.querySelector('meta[name=viewport]')) {
      var m = document.createElement('meta'); m.name = 'viewport'; m.content = 'width=device-width, initial-scale=1';
      document.head.appendChild(m);
    }
    var fonts = document.createElement('style'), look = document.createElement('style');
    document.head.appendChild(fonts); document.head.appendChild(look);
    var words = (document.body.innerText || '').split(/\s+/).length;
    function heads(){ return Array.prototype.filter.call(document.querySelectorAll('h2'), function(h){ return h.offsetHeight > 0; }); }
    function top(el){ return el.getBoundingClientRect().top + scrollY; }
    function state(){
      var max = Math.max(1, document.documentElement.scrollHeight - innerHeight);
      var p = Math.min(1, Math.max(0, scrollY / max)), hs = heads(), c = 0;
      for (var i = 0; i < hs.length; i++) { if (top(hs[i]) <= scrollY + innerHeight * 0.3) c = i + 1; }
      post({k: 's', p: p, w: words, c: c, n: hs.length});
    }
    var t; addEventListener('scroll', function(){ clearTimeout(t); t = setTimeout(state, 100); }, {passive: true});
    window.pbFonts = function(css){ fonts.textContent = css; };
    window.pbLook = function(css){ look.textContent = css; setTimeout(state, 60); };
    window.pbSeek = function(p){ scrollTo(0, p * Math.max(0, document.documentElement.scrollHeight - innerHeight)); state(); };
    window.pbTap = function(x, y){
      var el = document.elementFromPoint(x, y);
      if (el && el.closest && el.closest('a')) return;
      var f = x / innerWidth;
      if (f < 0.25) { scrollBy(0, -innerHeight * 0.88); post({k: 'turn'}); }
      else if (f > 0.75) { scrollBy(0, innerHeight * 0.88); post({k: 'turn'}); }
      else post({k: 'tap'});
    };
    window.pbChapter = function(d){
      var hs = heads(), y = scrollY, target = null, i;
      if (d > 0) { for (i = 0; i < hs.length; i++) { if (top(hs[i]) > y + 24) { target = hs[i]; break; } } }
      else { for (i = hs.length - 1; i >= 0; i--) { if (top(hs[i]) < y - 24) { target = hs[i]; break; } } }
      if (target) scrollTo(0, top(target) - 16); else if (d < 0) scrollTo(0, 0);
    };
    post({k: 'ready'});
    })();
    """#
}

// MARK: - 04 Text settings

private struct ReaderTextSheet: View {
    @Binding var size: Int
    @Binding var face: String
    @Binding var page: String
    @Environment(\.dismiss) private var dismiss

    private let sizes: [(Int, String)] = [(16, "Small"), (18, "Medium"), (21, "Large"), (24, "Extra large")]
    private var index: Int { sizes.firstIndex { $0.0 == size } ?? 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BookSheetHeader(title: "Text", done: "Done") { dismiss() }
            group("Size") {
                HStack(spacing: 8) {
                    Button("A−") { size = sizes[max(index - 1, 0)].0 }
                        .buttonStyle(CWButtonStyle(kind: .soft, size: .md, icon: true))
                        .disabled(index == 0)
                        .accessibilityLabel("Smaller")
                    Text("\(sizes[index].1) · \(sizes[index].0)")
                        .font(.geistMono(14, .medium, relativeTo: .subheadline)).monospacedDigit()
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity)
                    Button("A+") { size = sizes[min(index + 1, sizes.count - 1)].0 }
                        .buttonStyle(CWButtonStyle(kind: .soft, size: .md, icon: true))
                        .disabled(index == sizes.count - 1)
                        .accessibilityLabel("Larger")
                }
            }
            group("Typeface") {
                HStack(spacing: 8) {
                    swatch("Literata", on: face == ReaderFace.literata.rawValue, font: .custom("Literata-Regular", size: 16, relativeTo: .body)) {
                        face = ReaderFace.literata.rawValue
                    }
                    swatch("Geist", on: face == ReaderFace.geist.rawValue, font: .geist(16, .semibold)) { face = ReaderFace.geist.rawValue }
                }
            }
            group("Page") {
                HStack(spacing: 8) {
                    ForEach(ReaderPage.allCases, id: \.self) { p in
                        swatch(p.label, on: page == p.rawValue, font: .geist(14, .semibold, relativeTo: .subheadline),
                               fill: p.background, text: p.text) { page = p.rawValue }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .sensoryFeedback(.selection, trigger: "\(size)\(face)\(page)")
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surface)
        .environment(\.colorScheme, .light)
    }

    private func group<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).cw(.label).foregroundStyle(Color.muted)
            content()
        }
        .padding(.horizontal, CW.gutter)
    }

    private func swatch(_ title: String, on: Bool, font: Font, fill: Color? = nil, text: Color? = nil, run: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button(action: run) {
            Text(title)
                .font(font)
                .foregroundStyle(text ?? Color.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(fill ?? Color.clear, in: shape)
                .overlay(shape.strokeBorder(on ? Color.ink : Color.line2, lineWidth: on ? 2 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
