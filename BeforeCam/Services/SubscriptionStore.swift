import Combine
import Foundation
import StoreKit

/// Loads the subscription products and tracks which plan is active (StoreKit 2).
/// Nothing is stored by the app: the App Store is the source of truth on every launch.
@MainActor
final class SubscriptionStore: ObservableObject {
    @Published private(set) var products: [Offer: Product] = [:]
    @Published private(set) var plan: Plan?
    /// How the active plan was bought (a lifetime purchase wins over a subscription of the same size).
    @Published private(set) var activeBilling: Billing?
    @Published private(set) var loading = false
    @Published private(set) var loadFailed = false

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
        defer { loading = false }
        do {
            let found = try await Product.products(for: Offer.all.map(\.productID))
            var map: [Offer: Product] = [:]
            for product in found {
                if let offer = Offer(productID: product.id) { map[offer] = product }
            }
            products = map
            loadFailed = map.isEmpty
        } catch {
            loadFailed = true
        }
        #if DEBUG
        // Debug builds without products (simulator, no App Store Connect setup yet) stay usable.
        if products.isEmpty, plan == nil { plan = .portfolio; activeBilling = .lifetime }
        #endif
    }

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
    func purchase(_ offer: Offer) async throws -> Bool {
        guard let product = products[offer] else { return false }
        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            if case .verified(let transaction) = verification {
                await transaction.finish()
            }
            await refreshEntitlement()
            return self.plan != nil
        case .userCancelled, .pending:
            return false
        @unknown default:
            return false
        }
    }

    func restore() async {
        try? await AppStore.sync()
        await refreshEntitlement()
    }

    func priceText(for offer: Offer) -> String? {
        guard let product = products[offer] else { return nil }
        switch offer.billing {
        case .monthly: return String(format: L("paywall.perMonth"), locale: Locale.current, product.displayPrice)
        case .yearly: return String(format: L("paywall.perYear"), locale: Locale.current, product.displayPrice)
        case .lifetime: return product.displayPrice
        }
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
