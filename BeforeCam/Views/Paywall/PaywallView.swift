import SwiftUI

/// Plan picker. Shown at the end of onboarding, from Settings, and when a plan's property limit is reached.
struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// True when the sheet opened because the current plan is full.
    var reachedLimit = false
    /// Set by onboarding, which moves on instead of dismissing a sheet.
    var onDone: (() -> Void)?

    @State private var selected: Plan = .single
    @State private var billing: Billing = .lifetime
    @State private var purchasing = false
    @State private var errorMessage: String?
    @State private var purchasedCount = 0

    var body: some View {
        ScrollView {
            VStack(spacing: BC.Space.md) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(BC.Color.brand)
                    .padding(.top, BC.Space.xl)
                    .accessibilityHidden(true)
                Text("paywall.title")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                if reachedLimit {
                    Text("paywall.limit")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BC.Color.warning)
                        .multilineTextAlignment(.center)
                }

                Picker("paywall.title", selection: $billing) {
                    ForEach(Billing.allCases) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                VStack(spacing: BC.Space.xs) {
                    ForEach(Plan.allCases) { plan in
                        planRow(plan)
                    }
                }

                if store.loadFailed {
                    Text("paywall.unavailable")
                        .font(.footnote)
                        .foregroundStyle(BC.Color.danger)
                        .multilineTextAlignment(.center)
                }

                Button(action: subscribe) {
                    HStack {
                        if purchasing || store.loading { ProgressView().tint(.white) }
                        Text(billing == .lifetime ? LocalizedStringKey("paywall.buy") : LocalizedStringKey("paywall.subscribe"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(purchasing || store.loading || (selected == store.plan && billing == store.activeBilling))

                Button("paywall.notNow", action: finish)
                    .font(.subheadline.weight(.semibold))
                    .padding(.vertical, BC.Space.xxs)

                VStack(spacing: BC.Space.xs) {
                    Text("paywall.propertyNote")
                    Text("paywall.keepAccess")
                    switch billing {
                    case .monthly: Text("paywall.renewal")
                    case .yearly: Text("paywall.renewalYear")
                    case .lifetime: Text("paywall.lifetimeNote")
                    }
                }
                .font(.footnote)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)

                HStack(spacing: BC.Space.md) {
                    Button("paywall.restore") { Task { await restore() } }
                    if let terms = AppLinks.termsOfUse {
                        Button("paywall.terms") { openURL(terms) }
                    }
                    if let privacy = AppLinks.privacyPolicy {
                        Button("paywall.privacy") { openURL(privacy) }
                    }
                }
                .font(.footnote)
                .padding(.bottom, BC.Space.xxl)
            }
            .padding(.horizontal, BC.Space.xl)
        }
        .background(BC.Color.bgPrimary)
        .onAppear(perform: preselect)
        .task {
            if store.products.isEmpty { await store.loadProducts() }
        }
        .sensoryFeedback(.success, trigger: purchasedCount)
        .alert("capture.error.title", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func planRow(_ plan: Plan) -> some View {
        let isSelected = plan == selected
        return Button {
            selected = plan
        } label: {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: plan.symbol)
                    .font(.title3)
                    .foregroundStyle(BC.Color.brand)
                    .frame(width: 40, height: 40)
                    .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: plan.title)
                        .font(.headline)
                        .foregroundStyle(BC.Color.labelPrimary)
                    if let price = store.priceText(for: Offer(plan: plan, billing: billing)) {
                        Text(verbatim: price)
                            .font(.subheadline)
                            .foregroundStyle(BC.Color.labelSecondary)
                    }
                    if billing == .lifetime {
                        StatusPill(text: "paywall.bestValue", systemImage: "star.fill", tone: .sealed)
                    } else if billing == .yearly, let saving = store.yearlySavings(for: plan) {
                        Text(String(format: L("paywall.save"), locale: Locale.current, saving))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BC.Color.brand)
                    }
                    if plan == store.plan {
                        StatusPill(text: "paywall.current", systemImage: "checkmark", tone: .sealed)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelTertiary)
            }
            .padding(BC.Space.sm)
            .surfaceCard()
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func preselect() {
        guard let current = store.plan else { return }
        selected = Plan.allCases.first(where: { $0 > current }) ?? current
    }

    private func subscribe() {
        purchasing = true
        Task {
            defer { purchasing = false }
            do {
                if try await store.purchase(Offer(plan: selected, billing: billing)) {
                    purchasedCount += 1
                    finish()
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func restore() async {
        await store.restore()
        if store.plan != nil { finish() }
    }

    private func finish() {
        if let onDone { onDone() } else { dismiss() }
    }
}
