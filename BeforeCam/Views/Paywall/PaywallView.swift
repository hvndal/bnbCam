import SwiftUI

/// Why the paywall opened. Shown as one calm line above the plans.
enum PaywallReason {
    /// Tried to save or export the free first proof.
    case export
    /// Tried to take a second photo without a plan.
    case secondPhoto
    /// Tried to add a property without a plan.
    case newProperty

    var message: String {
        switch self {
        case .export: L("paywall.reason.export")
        case .secondPhoto: L("paywall.reason.secondPhoto")
        case .newProperty: L("paywall.reason.newProperty")
        }
    }
}

/// Crafted plan picker with animated Liquid Glass billing selector, tactile haptics,
/// staggered entrance choreography, and resilient StoreKit 2 purchasing.
struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// True when the sheet opened because the current plan is full.
    var reachedLimit = false
    /// What the person was trying to do when the paywall opened.
    var reason: PaywallReason? = nil
    /// Set by onboarding, which moves on instead of dismissing a sheet.
    var onDone: (() -> Void)?

    @Namespace private var billingNamespace
    @State private var selected: Plan = .single
    @State private var billing: Billing = .yearly
    @State private var purchasing = false
    @State private var restoring = false
    @State private var errorMessage: String?
    @State private var revealed = false

    private var selectedOffer: Offer {
        Offer(plan: selected, billing: billing)
    }

    private var suggestedPlan: Plan? {
        store.plan == nil ? UserRole.current?.suggestedPlan : nil
    }

    private var selectedTrialDays: Int? {
        store.plan == nil ? store.trialDays(for: selectedOffer) : nil
    }

    private var isAlreadyCurrent: Bool {
        selected == store.plan && billing == store.activeBilling
    }

    var body: some View {
        ZStack {
            AmbientCanvas(accent: BC.Color.brand, secondaryAccent: BC.Color.sealed)

            ScrollView(showsIndicators: false) {
                VStack(spacing: BC.Space.md) {
                    heroHeader
                        .softReveal(revealed, delay: 0.04, offsetY: 16, scale: 0.94)

                    if let reason, !reachedLimit {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundStyle(BC.Color.sealed)
                            Text(verbatim: reason.message)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BC.Color.labelPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .softReveal(revealed, delay: 0.12, offsetY: 12)
                    }

                    if reachedLimit {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(BC.Color.warning)
                            Text(verbatim: L("paywall.limit"))
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BC.Color.labelPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BC.Color.warningSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .softReveal(revealed, delay: 0.14, offsetY: 12)
                    }

                    billingSwitcher
                        .softReveal(revealed, delay: 0.18, offsetY: 14)

                    VStack(spacing: 10) {
                        ForEach(Array(Plan.allCases.enumerated()), id: \.element.id) { index, plan in
                            planRow(plan)
                                .softReveal(revealed, delay: 0.24 + Double(index) * 0.06, offsetY: 16)
                        }
                    }

                    if store.loadFailed {
                        VStack(spacing: BC.Space.xs) {
                            Text(verbatim: store.lastErrorMessage ?? L("paywall.unavailable"))
                                .font(.footnote)
                                .foregroundStyle(BC.Color.danger)
                                .multilineTextAlignment(.center)
                            Button {
                                Haptics.tap()
                                Task { await store.loadProducts() }
                            } label: {
                                Label("Retry", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(BC.Color.brand)
                        }
                        .padding(BC.Space.sm)
                        .frame(maxWidth: .infinity)
                        .background(BC.Color.dangerSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    ctaSection
                        .softReveal(revealed, delay: 0.50, offsetY: 16)

                    disclosures
                        .softReveal(revealed, delay: 0.58, offsetY: 12)
                }
                .padding(.horizontal, BC.Space.xl)
                .padding(.top, onDone == nil ? BC.Space.lg : BC.Space.xs)
                .padding(.bottom, BC.Space.xxl)
            }
        }
        .onAppear {
            preselect()
            revealed = true
        }
        .task {
            if store.products.isEmpty { await store.loadProducts() }
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Sections

    /// Header in the App Store screenshot language: cobalt-to-navy panel, app icon, white headline.
    private var heroHeader: some View {
        VStack(spacing: BC.Space.sm) {
            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(.white.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)

            StoreHeadline(title: L("paywall.title"), subtitle: L("paywall.subtitle"))

            HStack(spacing: 8) {
                SealedBadge(text: L("seal.sealedOnDevice"))
                if let days = selectedTrialDays {
                    Text(verbatim: String(format: L("paywall.trialBadge"), locale: activeAppLocale, days))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BC.Color.brandDeep)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.94), in: Capsule())
                }
            }
        }
        .padding(.vertical, BC.Space.xl)
        .padding(.horizontal, BC.Space.md)
        .frame(maxWidth: .infinity)
        .background(BC.Color.storeGradient, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
    }

    private func featureChip(_ icon: String, _ text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
            Text(verbatim: text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BC.Color.labelSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .surfaceCard(radius: 16)
    }

    private var billingSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(Billing.allCases) { option in
                let isActive = billing == option
                Button {
                    withAnimation(BC.Motion.snappySpring) {
                        billing = option
                    }
                    Haptics.selection()
                } label: {
                    HStack(spacing: 4) {
                        Text(verbatim: option.title)
                            .font(.subheadline.weight(.semibold))
                        if option == .lifetime {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(isActive ? .white : BC.Color.sealed)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(isActive ? .white : BC.Color.labelSecondary)
                    .background {
                        if isActive {
                            Capsule()
                                .fill(BC.Color.brandGradient)
                                .matchedGeometryEffect(id: "billingPill", in: billingNamespace)
                                .shadow(color: BC.Color.brand.opacity(0.25), radius: 8, y: 3)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(BC.Color.bgGrouped, in: Capsule())
    }

    private func planRow(_ plan: Plan) -> some View {
        let isSelected = plan == selected
        let offer = Offer(plan: plan, billing: billing)
        let price = store.priceText(for: offer)

        return Button {
            withAnimation(BC.Motion.snappySpring) {
                selected = plan
            }
            Haptics.selection()
        } label: {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: plan.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : BC.Color.brand)
                    .frame(width: 44, height: 44)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(BC.Color.brandGradient)
                        } else {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(BC.Color.brandSoft)
                        }
                    }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: plan.title)
                            .font(.headline)
                            .foregroundStyle(BC.Color.labelPrimary)
                        if plan == store.plan && billing == store.activeBilling {
                            StatusPill(verbatim: L("paywall.current"), systemImage: "checkmark", tone: .sealed)
                        } else if plan == suggestedPlan {
                            StatusPill(verbatim: L("paywall.suggested"), systemImage: "sparkles", tone: .brand)
                        }
                    }

                    HStack(spacing: 6) {
                        if let price {
                            Text(verbatim: price)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelSecondary)
                        } else if store.loading {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(BC.Color.bgGrouped)
                                .frame(width: 78, height: 14)
                        }

                        if billing == .lifetime && plan == .portfolio {
                            StatusPill(verbatim: L("paywall.bestValue"), systemImage: "star.fill", tone: .sealed)
                        } else if billing == .yearly, let saving = store.yearlySavings(for: plan) {
                            StatusPill(
                                verbatim: String(format: L("paywall.save"), locale: activeAppLocale, saving),
                                tone: .brand
                            )
                        }
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? BC.Color.brand : BC.Color.labelTertiary.opacity(0.6))
            }
            .padding(14)
            .surfaceCard(radius: BC.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : Color.clear, lineWidth: 2)
            )
            .shadow(color: isSelected ? BC.Color.brand.opacity(0.14) : .clear, radius: 12, y: 4)
            .scaleEffect(isSelected ? 1.01 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var ctaSection: some View {
        VStack(spacing: BC.Space.sm) {
            Button(action: subscribe) {
                HStack(spacing: 8) {
                    if purchasing || store.loading {
                        ProgressView().tint(.white)
                    }
                    Text(verbatim: primaryButtonTitle)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(purchasing || isAlreadyCurrent)

            if selectedTrialDays != nil, let price = store.priceText(for: selectedOffer) {
                Text(verbatim: String(format: L("paywall.trialThen"), locale: activeAppLocale, price))
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Haptics.selection()
                finish()
            } label: {
                Text(verbatim: L("paywall.notNow"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BC.Color.labelSecondary)
                    .padding(.vertical, 6)
            }
        }
        .padding(.top, 4)
    }

    private var primaryButtonTitle: String {
        if let days = selectedTrialDays {
            return String(format: L("paywall.startTrial"), locale: activeAppLocale, days)
        }
        let verb = billing == .lifetime ? L("paywall.buy") : L("paywall.subscribe")
        if let price = store.rawPriceText(for: selectedOffer) {
            return "\(verb) · \(price)"
        }
        return verb
    }

    private var disclosures: some View {
        VStack(spacing: BC.Space.sm) {
            VStack(spacing: 4) {
                Text(verbatim: L("paywall.propertyNote"))
                Text(verbatim: L("paywall.keepAccess"))
                switch billing {
                case .monthly: Text(verbatim: L("paywall.renewal"))
                case .yearly: Text(verbatim: L("paywall.renewalYear"))
                case .lifetime: Text(verbatim: L("paywall.lifetimeNote"))
                }
            }
            .font(.caption)
            .foregroundStyle(BC.Color.labelSecondary)
            .multilineTextAlignment(.center)

            HStack(spacing: BC.Space.md) {
                Button {
                    Task { await restore() }
                } label: {
                    if restoring {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Text(verbatim: L("paywall.restore"))
                    }
                }
                .disabled(restoring)

                if let terms = AppLinks.termsOfUse {
                    Button(L("paywall.terms")) { openURL(terms) }
                }
                if let privacy = AppLinks.privacyPolicy {
                    Button(L("paywall.privacy")) { openURL(privacy) }
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(BC.Color.brand)
        }
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func preselect() {
        if let current = store.plan {
            selected = Plan.allCases.first(where: { $0 > current }) ?? current
        } else {
            selected = UserRole.current?.suggestedPlan ?? .single
            // A free trial only exists on subscriptions, so open on yearly; lifetime stays one tap away.
            billing = .yearly
        }
    }

    private func subscribe() {
        Haptics.tap()
        purchasing = true
        Task {
            defer { purchasing = false }
            do {
                if try await store.purchase(selectedOffer) {
                    Haptics.success()
                    finish()
                }
            } catch {
                Haptics.error()
                errorMessage = error.localizedDescription
            }
        }
    }

    private func restore() async {
        Haptics.tap()
        restoring = true
        defer { restoring = false }
        do {
            if try await store.restore() {
                Haptics.success()
                finish()
            } else {
                Haptics.warning()
            }
        } catch {
            Haptics.error()
            errorMessage = error.localizedDescription
        }
    }

    private func finish() {
        if let onDone { onDone() } else { dismiss() }
    }
}
