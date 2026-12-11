import Foundation

/// The paid plans. Each one is a monthly auto-renewable subscription in the same group,
/// so people can move up or down between them in the App Store.
enum Plan: String, CaseIterable, Identifiable, Comparable {
    case single, plus, portfolio

    var id: String { rawValue }

    /// Product IDs as they must be created in App Store Connect.
    var productID: String { "com.beforecam.app.sub.\(rawValue).monthly" }

    init?(productID: String) {
        guard let match = Plan.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = match
    }

    /// How many properties can have a current or upcoming stay at once. nil means no limit.
    var propertyLimit: Int? {
        switch self {
        case .single: 1
        case .plus: 5
        case .portfolio: nil
        }
    }

    private var rank: Int {
        switch self {
        case .single: 0
        case .plus: 1
        case .portfolio: 2
        }
    }

    static func < (lhs: Plan, rhs: Plan) -> Bool { lhs.rank < rhs.rank }

    var symbol: String {
        switch self {
        case .single: "house"
        case .plus: "building.2"
        case .portfolio: "building.columns"
        }
    }

    var title: String {
        switch self {
        case .single: L("plan.single")
        case .plus: String(format: L("plan.plus"), locale: Locale.current, propertyLimit ?? 0)
        case .portfolio: L("plan.portfolio")
        }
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
        Set(stays.filter { $0.bucket(at: date) != .past }.map { placeKey($0.name) })
    }

    static func canAddStay(named name: String, activePlaces: Set<String>, plan: Plan?) -> Bool {
        guard let plan else { return false }
        guard let limit = plan.propertyLimit else { return true }
        return activePlaces.contains(placeKey(name)) || activePlaces.count < limit
    }
}
