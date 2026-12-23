import Foundation

/// How many properties a plan covers. Each plan can be bought monthly, yearly or once (lifetime).
/// Monthly and yearly are auto-renewable subscriptions in one subscription group, so people can move
/// up or down in the App Store. Lifetime is a one-time (non-consumable) purchase.
enum Plan: String, CaseIterable, Identifiable, Comparable {
    case single, duo, trio, portfolio

    var id: String { rawValue }

    /// Where onboarding's "how many places" answer is kept. It only pre-selects a plan on the paywall.
    static let suggestedKey = "suggestedPlan_v1"

    static var suggested: Plan? {
        UserDefaults.standard.string(forKey: suggestedKey).flatMap(Plan.init(rawValue:))
    }

    /// How many properties can have a current or upcoming stay at once. nil means no limit.
    var propertyLimit: Int? {
        switch self {
        case .single: 1
        case .duo: 2
        case .trio: 3
        case .portfolio: nil
        }
    }

    private var rank: Int {
        switch self {
        case .single: 0
        case .duo: 1
        case .trio: 2
        case .portfolio: 3
        }
    }

    static func < (lhs: Plan, rhs: Plan) -> Bool { lhs.rank < rhs.rank }

    var symbol: String {
        switch self {
        case .single: "house"
        case .duo: "house.and.flag"
        case .trio: "building.2"
        case .portfolio: "building.columns"
        }
    }

    /// Painted cottages in the asset catalog shown on the plan picker: one, two, three, a village.
    var artName: String {
        switch self {
        case .single: "PlanSingle"
        case .duo: "PlanDuo"
        case .trio: "PlanTrio"
        case .portfolio: "PlanPortfolio"
        }
    }

    var title: String {
        switch self {
        case .single: L("plan.single")
        case .duo, .trio: String(format: L("plan.plus"), locale: activeAppLocale, propertyLimit ?? 0)
        case .portfolio: L("plan.portfolio")
        }
    }
}

/// How a plan is paid for.
enum Billing: String, CaseIterable, Identifiable {
    case monthly, yearly, lifetime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .monthly: L("billing.monthly")
        case .yearly: L("billing.yearly")
        case .lifetime: L("billing.lifetime")
        }
    }
}

/// One product in App Store Connect: a plan bought a certain way.
struct Offer: Hashable {
    let plan: Plan
    let billing: Billing

    /// Product IDs exactly as they must be created in App Store Connect:
    /// com.beforecam.app.sub.<plan>.monthly, com.beforecam.app.sub.<plan>.yearly, com.beforecam.app.lifetime.<plan>
    var productID: String {
        billing == .lifetime
            ? "com.beforecam.app.lifetime.\(plan.rawValue)"
            : "com.beforecam.app.sub.\(plan.rawValue).\(billing.rawValue)"
    }

    static let all: [Offer] = Plan.allCases.flatMap { plan in Billing.allCases.map { Offer(plan: plan, billing: $0) } }

    init(plan: Plan, billing: Billing) {
        self.plan = plan
        self.billing = billing
    }

    init?(productID: String) {
        guard let match = Offer.all.first(where: { $0.productID == productID }) else { return nil }
        self = match
    }
}

/// What a plan allows. Kept free of StoreKit so it can be unit tested.
enum PlanRules {
    /// Two stays belong to the same property when their names match, ignoring case, accents and outer spaces.
    static func placeKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Properties that count against the plan: those with a current or upcoming stay.
    /// Past stays never count, and stay readable and exportable whatever the plan.
    static func activePlaces(in stays: [Stay], at date: Date = .now) -> Set<String> {
        Set(stays.filter { !$0.isQuickCapture && $0.bucket(at: date) != .past }.map { placeKey($0.name) })
    }

    static func canAddStay(named name: String, activePlaces: Set<String>, plan: Plan?) -> Bool {
        guard let plan else { return false }
        guard let limit = plan.propertyLimit else { return true }
        return activePlaces.contains(placeKey(name)) || activePlaces.count < limit
    }
}
