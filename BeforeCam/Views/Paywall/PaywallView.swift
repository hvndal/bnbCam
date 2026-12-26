import SwiftUI

/// Crafted plan picker with animated Liquid Glass billing selector, tactile haptics,
/// staggered entrance choreography, and resilient StoreKit 2 purchasing.
struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// True when the sheet opened because the current plan is full.
    var reachedLimit = false
    /// Set by onboarding, which moves on instead of dismissing a sheet.
    var onDone: (() -> Void)?

    @Namespace private var billingNamespace
    @State private var selected: Plan = .single
    @State private var billing: Billing = .monthly
    @State private var purchasing = false
    @State private var restoring = false
    @State private var errorMessage: String?
    @State private var statusMessage: String?
    @State private var revealed = false

    private var selectedOffer: Offer {
        Offer(plan: selected, billing: billing)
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
                        .background {
                            // An opaque card under the amber tint keeps the text readable where the hero fades out behind it.
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(BC.Color.bgSecondary)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BC.Color.warningSoft))
                        }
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
                                Label(L("action.retry"), systemImage: "arrow.clockwise")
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
                // The brand hero sits behind the top of the content and scrolls with it. It is opaque for most of
                // its height, then fades to clear, so the normal background shows below it.
                .background(alignment: .top) {
                    ZStack {
                        BCBackdrop(kind: .hero)
                        // Spec 3.3 rule 3: grain on every brand gradient, so the dark blues do not band.
                        if !reduceTransparency {
                            GrainOverlay()
                        }
                    }
                    .frame(height: 300)
                    .clipped()
                        .mask(
                            LinearGradient(
                                stops: [
                                    Gradient.Stop(color: .white, location: 0),
                                    Gradient.Stop(color: .white, location: 0.72),
                                    Gradient.Stop(color: .clear, location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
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
        .alert(L("paywall.restore"), isPresented: Binding(get: { statusMessage != nil }, set: { if !$0 { statusMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(statusMessage ?? "")
        }
    }

    // MARK: - Sections

    private var heroHeader: some View {
        VStack(spacing: BC.Space.sm) {
            ZStack {
                Circle()
                    .fill(BC.Color.brandSoft)
                    .frame(width: 72, height: 72)
                Image("BrandMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    // A cream rim, so the royal half of the mark still reads on the royal hero.
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(BC.Color.cream.opacity(0.35), lineWidth: 1))
                    .shadow(color: BC.Color.brand.opacity(0.30), radius: 12, y: 6)
            }

            // Cream on the royal hero. With Reduce Transparency the hero is a plain bgPrimary, so use the normal label colour.
            Text(verbatim: L("paywall.title"))
                .font(BC.Typeface.display(30))
                .multilineTextAlignment(.center)
                .foregroundStyle(reduceTransparency ? BC.Color.labelPrimary : BC.Color.cream)

            HStack(spacing: 8) {
                featureChip("checkmark.shield.fill", L("seal.sealedOnDevice"), tint: BC.Color.sealed)
                featureChip("doc.richtext.fill", L("paywall.chip.export"), tint: BC.Color.brand)
            }
        }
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
                PaintedTile(imageName: plan.artName, size: 68)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: plan.title)
                            .font(.headline)
                            .foregroundStyle(BC.Color.labelPrimary)
                        if plan == store.plan && billing == store.activeBilling {
                            StatusPill(verbatim: L("paywall.current"), systemImage: "checkmark", tone: .sealed)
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

                        if billing == .yearly, let saving = store.yearlySavings(for: plan) {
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
            .padding(10)
            .padding(.trailing, 4)
            .surfaceCard(radius: BC.Radius.lg)
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous)
                    .stroke(isSelected ? BC.Color.brand : Color.clear, lineWidth: 2)
            )
            .shadow(color: isSelected ? BC.Color.brand.opacity(0.14) : .clear, radius: 12, y: 4)
            .scaleEffect(isSelected ? 1.01 : 1.0)
        }
        .buttonStyle(PressableCardStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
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
            .disabled(purchasing || isAlreadyCurrent || store.loading || store.products[selectedOffer] == nil)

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
        let verb = billing == .lifetime ? L("paywall.buy") : L("paywall.subscribe")
        if let price = store.priceText(for: selectedOffer) {
            return "\(verb) · \(price)"
        }
        return verb
    }

    private var selectedPlanSummary: String {
        let period = billing.title
        if let price = store.priceText(for: selectedOffer) {
            return "\(selected.title) (\(period)) · \(price)"
        }
        return "\(selected.title) (\(period))"
    }

    private var disclosures: some View {
        VStack(spacing: BC.Space.sm) {
            VStack(spacing: 4) {
                Text(verbatim: selectedPlanSummary)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: L("paywall.propertyNote"))
                Text(verbatim: L("paywall.keepAccess"))
                switch billing {
                case .monthly:
                    Text(verbatim: "Payment is charged to your Apple Account at confirmation of purchase. Subscriptions automatically renew monthly unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in App Store Account Settings.")
                case .yearly:
                    Text(verbatim: "Payment is charged to your Apple Account at confirmation of purchase. Subscriptions automatically renew yearly unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in App Store Account Settings.")
                case .lifetime:
                    Text(verbatim: L("paywall.lifetimeNote"))
                }
            }
            .font(.caption)
            .foregroundStyle(BC.Color.labelSecondary)
            .multilineTextAlignment(.center)

            HStack(spacing: BC.Space.sm) {
                Button {
                    Task { await restore() }
                } label: {
                    if restoring {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Text(verbatim: L("paywall.restore"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .disabled(restoring)

                if let terms = AppLinks.termsOfUse {
                    Button {
                        openURL(terms)
                    } label: {
                        Text(verbatim: L("paywall.terms"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                if let privacy = AppLinks.privacyPolicy {
                    Button {
                        openURL(privacy)
                    } label: {
                        Text(verbatim: L("paywall.privacy"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(BC.Color.brand)

            if billing != .lifetime, let manage = AppLinks.manageSubscriptions {
                Button {
                    openURL(manage)
                } label: {
                    Text(verbatim: "Manage Subscriptions")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(BC.Color.labelSecondary)
                        .underline()
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func preselect() {
        if let current = store.plan {
            selected = Plan.allCases.first(where: { $0 > current }) ?? current
        } else {
            // The plan that matches the property count picked in onboarding, else the smallest.
            selected = Plan.suggested ?? .single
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
                statusMessage = "No previous purchases were found for this Apple Account."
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
