import SwiftUI
import StoreKit

/// The Plus paywall (AppPlus 01–04): one large sheet, three leads. Present it
/// with `.sheet`; it sizes and backs itself. `onUnlocked` fires once the
/// purchase or restore is confirmed (the Jazy lead at once, so the ask
/// resumes; the others after the "You're on Plus." page); `onDismiss` when it
/// closes any other way (close button or swipe).
struct PlusPaywallView: View {
    /// Which feature opened it — analytics metadata, the headline and the lead row.
    var feature: Feature = .jazy
    let onUnlocked: () -> Void
    let onDismiss: () -> Void
    /// "Ask Jazy now" on the purchase-done page. Nil leaves Done alone.
    var onAskJazy: (() -> Void)? = nil

    enum Feature: String, CaseIterable {
        case jazy, scan, taste
        var headline: String {
            switch self {
            case .jazy:  return "Ask Jazy anything about your next read."
            case .scan:  return "Scan every cover you wonder about."
            case .taste: return "See the whole shape of your taste."
            }
        }
        var body: String {
            switch self {
            case .jazy:  return "Jazy reads your shelf, your ratings and your thoughts, then talks you to the right book. Plus keeps the conversation open."
            case .scan:  return "Free readers get 3 scans a month. Plus makes Scan & Know unlimited, and opens Ask Jazy too."
            case .taste: return "Your taste axes, how they shift, and the patterns behind your ratings — the full mirror, on Plus."
            }
        }
        /// The feature row: icon, name, one line.
        var row: (icon: String, title: String, line: String) {
            switch self {
            case .jazy:  return ("sparkles", "Ask Jazy", "Talk to Jazy about your next read, any time.")
            case .scan:  return ("viewfinder", "Unlimited Scan & Know", "Scan every cover you wonder about.")
            case .taste: return ("chart.bar", "Your full taste", "Taste axes, how they shift, and why you rate what you rate.")
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = PlusStore.shared
    @State private var selected: PlusStore.ProductID = .yearly
    @State private var message: String?
    @State private var busy = false
    @State private var unlocked = false
    /// The caller's after-purchase step ran (button, or the sheet closing).
    @State private var finished = false
    @State private var startle = false

    private var selectedProduct: Product? { store.products.first { $0.id == selected.rawValue } }

    var body: some View {
        Group {
            if unlocked && feature != .jazy {
                done.transition(.opacity)
            } else {
                paywall
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Color.surface)
        .sensoryFeedback(.success, trigger: unlocked)
        .task {
            Analytics.track("paywall_viewed", metadata: ["feature": feature.rawValue, "surface": "app"])
            await store.loadProducts()
            await loadTrial()
        }
        .onDisappear { if unlocked { finish(onUnlocked) } else { onDismiss() } }
    }

    private var paywall: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                        .cwGlassCircle()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView {
                VStack(spacing: 0) {
                    hero
                    features.padding(.top, 20)
                    plans.padding(.top, 20)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)

            cta
        }
    }

    /// 04 · Purchase done, after the system purchase sheet.
    private var done: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text("PLUS").font(.geistMono(11, .semibold, relativeTo: .caption2)).tracking(1.3)
                    }
                    .foregroundStyle(Color.onInk)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 28)
                    .background(Color.ink, in: Capsule())
                    PipFace(excited: startle).pipSized(72).accessibilityHidden(true)
                    Text("You're on Plus.").cw(.title1).foregroundStyle(Color.ink)
                    Text("Ask Jazy, unlimited scans and your full taste are open.")
                        .cw(.callout).foregroundStyle(Color.ink2)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 28)
                .padding(.top, 60)
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack(spacing: 10) {
                if let onAskJazy {
                    Button("Ask Jazy now") { finish(onAskJazy) }
                        .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                    CWLinkButton("Done") { finish(onUnlocked) }.padding(.top, 4)
                } else {
                    Button("Done") { finish(onUnlocked) }
                        .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .task {
            startle = true
            try? await Task.sleep(for: .seconds(0.6))
            startle = false
        }
    }

    /// Runs the caller's after-purchase step once, however the sheet ends.
    private func finish(_ action: () -> Void) {
        guard !finished else { return }
        finished = true
        action()
    }

    private func didUnlock() {
        withAnimation(.cwOut()) { unlocked = true }
        // Board "After": a purchase from Ask Jazy goes straight back to the ask.
        if feature == .jazy { finish(onUnlocked) }
    }

    private var hero: some View {
        VStack(spacing: 10) {
            PipFace().pipSized(52).accessibilityHidden(true)
            Text("Paperboxd Plus").cw(.label).foregroundStyle(Color.muted)
            Text(feature.headline).cw(.title1).foregroundStyle(Color.ink)
            Text(feature.body).cw(.callout).foregroundStyle(Color.ink2)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
    }

    /// Three rows, the lead one in ink.
    private var features: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach([feature] + Feature.allCases.filter { $0 != feature }, id: \.self) { f in
                let lead = f == feature
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: f.row.icon)
                        .font(.system(size: 17))
                        .foregroundStyle(lead ? Color.onInk : Color.ink)
                        .frame(width: 40, height: 40)
                        .background(lead ? Color.ink : Color.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.row.title).font(.geist(16, .semibold, relativeTo: .headline)).foregroundStyle(Color.ink)
                        Text(f.row.line).font(.geist(14, relativeTo: .subheadline)).foregroundStyle(Color.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var plans: some View {
        if store.products.isEmpty {
            Group {
                if store.productsUnavailable {
                    Button("Plans unavailable · Tap to retry") {
                        Task { await store.loadProducts(); await loadTrial() }
                    }
                    .buttonStyle(.plain)
                    .cw(.label)
                    .foregroundStyle(Color.ink)
                } else {
                    HStack(spacing: 8) {
                        PBSpinner()
                        Text("Loading plans").cw(.label).foregroundStyle(Color.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 96)
        } else {
            HStack(alignment: .top, spacing: 10) {
                // Yearly first: it is the selected default.
                ForEach(store.products.sorted { a, _ in a.id == PlusStore.ProductID.yearly.rawValue }, id: \.id) { product in
                    planCard(product)
                }
            }
        }
    }

    private func planCard(_ product: Product) -> some View {
        let id = PlusStore.ProductID(rawValue: product.id)
        let yearly = id == .yearly
        let isOn = id == selected
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            if let id { selected = id; Task { await loadTrial() } }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if yearly {
                    Text("Two months free")
                        .font(.geist(12, .semibold, relativeTo: .caption))
                        .foregroundStyle(Color.onInk)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 24)
                        .background(Color.ink, in: Capsule())
                } else {
                    Color.clear.frame(height: 24)
                }
                Text(yearly ? "Yearly" : "Monthly")
                    .font(.geist(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Color.ink)
                Text("\(product.displayPrice) / \(yearly ? "year" : "month")")
                    .font(.geistMono(15, .semibold, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(shape.strokeBorder(isOn ? Color.ink : Color.line2, lineWidth: isOn ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var cta: some View {
        VStack(spacing: 10) {
            if let message {
                Text(message).cw(.footnote).foregroundStyle(Color.ink)
            }
            Button {
                Task { await buy() }
            } label: {
                Text(busy ? "Opening App Store" : (trialDays > 0 ? "Start \(trialDays)-day free trial" : "Start Plus"))
            }
            .buttonStyle(CWButtonStyle(kind: .ink, fullWidth: true))
            .disabled(busy || store.products.isEmpty)

            if trialDays > 0, let product = selectedProduct {
                Text("Free for \(trialDays) days, then \(product.displayPrice) / \(selected == .yearly ? "year" : "month")")
                    .cw(.footnote)
                    .foregroundStyle(Color.muted)
            }

            HStack(spacing: 16) {
                Button("Restore purchases") { Task { await restore() } }
                Link("Terms", destination: URL(string: "https://paperboxd.in/terms")!)
                Link("Privacy", destination: URL(string: "https://paperboxd.in/privacy")!)
            }
            .buttonStyle(.plain)
            .font(.geist(12, .medium, relativeTo: .caption))
            .foregroundStyle(Color.muted)
            .frame(minHeight: 32)

            // App Store guideline 3.1.2: price, period and auto-renew terms
            // must be stated where the subscription is sold.
            Text("Auto-renews until cancelled. Charged to your Apple ID at confirmation; manage or cancel in Settings › Apple ID › Subscriptions.")
                .font(.geist(11.5, relativeTo: .caption2))
                .foregroundStyle(Color.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    /// Days of introductory free trial on the selected plan, 0 when none or
    /// the Apple ID has already used it. StoreKit applies it automatically at
    /// purchase; this only decides the copy.
    @State private var trialDays = 0

    private func loadTrial() async {
        guard let product = store.products.first(where: { $0.id == selected.rawValue }),
              let sub = product.subscription,
              let offer = sub.introductoryOffer, offer.paymentMode == .freeTrial,
              await sub.isEligibleForIntroOffer else { trialDays = 0; return }
        let p = offer.period
        trialDays = p.unit == .week ? p.value * 7 : (p.unit == .day ? p.value : 0)
    }

    private func buy() async {
        guard let product = store.products.first(where: { $0.id == selected.rawValue }) else { return }
        Analytics.track("premium_cta_clicked", metadata: ["feature": feature.rawValue, "plan": selected.rawValue])
        busy = true
        message = nil
        defer { busy = false }
        do {
            if try await store.purchase(product) {
                didUnlock()
            } else if store.isActive == false {
                message = "Purchase not completed."
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func restore() async {
        busy = true
        message = nil
        defer { busy = false }
        if await store.restore() {
            didUnlock()
        } else {
            message = "No Plus subscription found for this Apple ID."
        }
    }
}
