import SwiftUI
import SpriteKit

/// The three "while-you-wait" games.
enum ScanGameKind: CaseIterable {
    case breakout, catchDrops, stack

    var title: String {
        switch self {
        case .breakout:   return "Break some spines"
        case .catchDrops: return "Catch the drops"
        case .stack:      return "Stack the shelf"
        }
    }
    var sub: String {
        switch self {
        case .breakout:   return "Drag to move the paddle · tap to serve"
        case .catchDrops: return "Drag the shelf · don't let them fall"
        case .stack:      return "Tap to drop · line them up to build higher"
        }
    }
    var hudLabel: String {
        switch self {
        case .breakout:   return "Spines"
        case .catchDrops: return "Caught"
        case .stack:      return "Height"
        }
    }
    /// `true` → HUD hint shows hearts (lives); `false` → shows "best N".
    var usesLives: Bool { self != .stack }

    func makeScene() -> SKScene {
        let scene: SKScene
        switch self {
        case .breakout:   let s = ScanGameScene(); s.dark = false; scene = s
        case .catchDrops: let s = ScanCatchScene(); s.dark = false; scene = s
        case .stack:      let s = ScanStackScene(); s.dark = false; scene = s
        }
        scene.scaleMode = .resizeFill
        return scene
    }
}

/// The game, slid up over the analysis (AppScanAnalyzing 02–04): a paper
/// ground, a surface canvas card under an ink HUD, the cover palette. A random
/// game opens; New swaps to another; close returns to the analysis. It never
/// stops on its own — the result lands in a sheet over the top.
struct ScanGameHost: View {
    let onClose: () -> Void

    @State private var kind: ScanGameKind
    @State private var scene: SKScene
    @State private var score = 0
    @State private var lives = 3
    @State private var best = 0

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        let k = ScanGameKind.allCases.randomElement() ?? .breakout
        _kind = State(initialValue: k)
        _scene = State(initialValue: k.makeScene())
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            shell
                .padding(.horizontal, CW.gutter)
                .padding(.top, 14)
                .frame(maxHeight: .infinity)
            Text("\(kind.sub) · never stops on its own")
                .cw(.label)
                .foregroundStyle(Color.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CW.gutter)
                .padding(.top, 12)
                .padding(.bottom, 14)
        }
        .background(Color.paper.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: kind)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScanGameHUDChanged"))) { note in
            if let s = note.userInfo?["score"] as? Int { score = s }
            if let l = note.userInfo?["lives"] as? Int { lives = l }
            if let b = note.userInfo?["best"] as? Int { best = b }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    LiveDot()
                    Text("Analyzing · background").cw(.label).foregroundStyle(Color.muted)
                }
                Text(kind.title)
                    .font(.geist(19, .semibold, relativeTo: .title3))
                    .tracking(-0.3)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: newGame) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                    Text("New")
                }
            }
            .buttonStyle(CWButtonStyle(kind: .line, size: .sm))
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(CWButtonStyle(kind: .ink, size: .sm, icon: true))
            .accessibilityLabel("Close the game")
        }
        .padding(.horizontal, CW.gutter)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private var shell: some View {
        let shape = RoundedRectangle(cornerRadius: CW.cardRadius, style: .continuous)
        return VStack(spacing: 0) {
            HStack {
                Text("\(kind.hudLabel) · \(score)")
                Spacer()
                Text(hint)
            }
            .font(.geistMono(11, .medium))
            .tracking(0.88)
            .textCase(.uppercase)
            .foregroundStyle(Color.onInk)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Color.ink)
            .accessibilityElement(children: .combine)

            SpriteView(scene: scene, options: [.ignoresSiblingOrder])
                .id(ObjectIdentifier(scene))   // force a fresh SpriteView when the game swaps
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(kind.title)
        }
        .background(Color.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
    }

    private var hint: String {
        if kind.usesLives {
            let l = max(0, min(3, lives))
            return String(repeating: "♥", count: l) + String(repeating: "·", count: 3 - l)
        }
        return "Best \(best)"
    }

    private func newGame() {
        let next = ScanGameKind.allCases.filter { $0 != kind }.randomElement() ?? kind
        kind = next
        scene = next.makeScene()
        score = 0; lives = 3; best = 0
    }
}
