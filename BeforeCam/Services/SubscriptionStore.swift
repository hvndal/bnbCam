import Combine
import Foundation
import StoreKit

/// Loads the subscription products and tracks which plan is active (StoreKit 2).
/// Nothing is stored by the app: the App Store is the source of truth on every launch.
@MainActor
final class SubscriptionStore: ObservableObject {
    enum PurchaseError: LocalizedError {
        case productUnavailable(String)
        case unverifiedTransaction

        var errorDescription: String? {
            switch self {
            case .productUnavailable(let productID):
                return "\(L("paywall.unavailable")) (\(productID))"
            case .unverifiedTransaction:
                return L("paywall.unavailable")
            }
        }
    }

    @Published private(set) var products: [Offer: Product] = [:]
    @Published private(set) var plan: Plan?
    /// How the active plan was bought (a lifetime purchase wins over a subscription of the same size).
    @Published private(set) var activeBilling: Billing?
    @Published private(set) var loading = false
    @Published private(set) var loadFailed = false
    @Published private(set) var lastErrorMessage: String?
    /// Free-trial length in days for subscriptions this Apple ID can still get a trial on.
    /// Filled from the introductory offers set up in App Store Connect (7 days), never hard-coded.
    @Published private(set) var trialDays: [Offer: Int] = [:]

    private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlement()
            await self?.loadProducts()
        }
    }

    deinit { updates?.cancel() }

    func loadProducts() async {
        guard !loading else { return }
        loading = true
        lastErrorMessage = nil
        defer { loading = false }
        do {
            let requestedIDs = Offer.all.map(\.productID)
            let found = try await Product.products(for: requestedIDs)
            var map: [Offer: Product] = [:]
            for product in found {
                if let offer = Offer(productID: product.id) { map[offer] = product }
            }
            products = map
            loadFailed = map.isEmpty
            if map.isEmpty {
                lastErrorMessage = L("paywall.unavailable")
            }
        } catch {
            loadFailed = true
            lastErrorMessage = error.localizedDescription
        }
        await refreshTrialEligibility()
        #if DEBUG
        // Debug builds without products (simulator, no App Store Connect setup yet) stay usable.
        if products.isEmpty, plan == nil { plan = .portfolio; activeBilling = .lifetime }
        #endif
    }

    /// Reads each subscription's introductory free trial and whether this Apple ID is still eligible for it.
    func refreshTrialEligibility() async {
        var found: [Offer: Int] = [:]
        for (offer, product) in products where offer.billing != .lifetime {
            guard let subscription = product.subscription,
                  let intro = subscription.introductoryOffer,
                  intro.paymentMode == .freeTrial,
                  await subscription.isEligibleForIntroOffer else { continue }
            let period = intro.period
            let days: Int
            switch period.unit {
            case .day: days = period.value
            case .week: days = period.value * 7
            case .month: days = period.value * 30
            case .year: days = period.value * 365
            @unknown default: days = period.value
            }
            found[offer] = days
        }
        trialDays = found
    }

    /// Trial length for an offer, or nil when there is no trial (lifetime, already used, or not set up).
    func trialDays(for offer: Offer) -> Int? { trialDays[offer] }

    func refreshEntitlement() async {
        var best: Offer?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil,
                  let owned = Offer(productID: transaction.productID) else { continue }
            if let current = best {
                if owned.plan > current.plan || (owned.plan == current.plan && owned.billing == .lifetime) { best = owned }
            } else {
                best = owned
            }
        }
        plan = best?.plan
        activeBilling = best?.billing
    }

    /// Returns true when the purchase went through and a plan is now active.
    /// Automatically re-fetches products if StoreKit hadn't loaded yet, and surfaces real errors instead of failing silently.
    func purchase(_ offer: Offer) async throws -> Bool {
        if products[offer] == nil {
            await loadProducts()
        }
        guard let product = products[offer] else {
            throw PurchaseError.productUnavailable(offer.productID)
        }
        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
                await refreshEntitlement()
                // Even if entitlement sync lags slightly on Sandbox/TestFlight, honor the verified purchase immediately.
                if plan == nil || (offer.plan > (plan ?? .single)) || (offer.plan == plan && offer.billing == .lifetime) {
                    plan = offer.plan
                    activeBilling = offer.billing
                }
                return true
            case .unverified(_, let error):
                throw error
            }
        case .userCancelled, .pending:
            return false
        @unknown default:
            return false
        }
    }

    func restore() async throws -> Bool {
        try await AppStore.sync()
        await refreshEntitlement()
        return plan != nil
    }

    func priceText(for offer: Offer) -> String? {
        guard let product = products[offer] else { return nil }
        switch offer.billing {
        case .monthly: return String(format: L("paywall.perMonth"), locale: activeAppLocale, product.displayPrice)
        case .yearly: return String(format: L("paywall.perYear"), locale: activeAppLocale, product.displayPrice)
        case .lifetime: return product.displayPrice
        }
    }

    func rawPriceText(for offer: Offer) -> String? {
        products[offer]?.displayPrice
    }

    /// Whole-number percentage the yearly price saves compared with twelve monthly payments.
    func yearlySavings(for plan: Plan) -> Int? {
        guard let monthly = products[Offer(plan: plan, billing: .monthly)]?.price,
              let yearly = products[Offer(plan: plan, billing: .yearly)]?.price,
              monthly > 0 else { return nil }
        let percent = (1 - NSDecimalNumber(decimal: yearly / (monthly * 12)).doubleValue) * 100
        return percent >= 1 ? Int(percent.rounded()) : nil
    }
}

/// Links the paywall must show. The privacy policy address is set once in project.yml (BCPrivacyURL).
enum AppLinks {
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    static let manageSubscriptions = URL(string: "https://apps.apple.com/account/subscriptions")
    static var privacyPolicy: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "BCPrivacyURL") as? String, !raw.isEmpty else { return nil }
        return URL(string: raw)
    }
}
