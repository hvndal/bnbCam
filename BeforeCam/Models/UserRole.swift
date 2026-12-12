import Foundation

/// Who is using BeforeCam, picked once in onboarding (Quick Setup). It only personalises
/// wording and which plan is suggested first; every feature stays available to everyone.
enum UserRole: String, CaseIterable, Identifiable {
    /// Owns one or two rentals and usually documents them personally (or their cleaner does).
    case owner
    /// Manages several units for themselves or for clients.
    case manager
    /// Guest or tenant protecting a deposit.
    case guest

    static let storageKey = "userRole"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .owner: L("role.pick.owner")
        case .manager: L("role.pick.manager")
        case .guest: L("role.pick.guest")
        }
    }

    var detail: String {
        switch self {
        case .owner: L("role.pick.owner.detail")
        case .manager: L("role.pick.manager.detail")
        case .guest: L("role.pick.guest.detail")
        }
    }

    var symbol: String {
        switch self {
        case .owner: "house"
        case .manager: "building.2"
        case .guest: "suitcase.rolling"
        }
    }

    /// Painted portrait in the asset catalog shown on the role picker.
    var artName: String {
        switch self {
        case .owner: "RoleOwner"
        case .manager: "RoleManager"
        case .guest: "RoleGuest"
        }
    }

    /// Plan highlighted first on the paywall.
    var suggestedPlan: Plan {
        switch self {
        case .owner: .duo
        case .manager: .portfolio
        case .guest: .single
        }
    }

    /// Role written on the first stay created for the free photo.
    var stayRole: StayRole {
        switch self {
        case .owner: .host
        case .manager: .landlord
        case .guest: .guest
        }
    }

    /// Name given to the stay that holds the free first photo. The user can rename it later.
    var firstStayName: String {
        switch self {
        case .owner, .manager: L("firstProof.stayName.host")
        case .guest: L("firstProof.stayName.guest")
        }
    }

    static var current: UserRole? {
        UserDefaults.standard.string(forKey: storageKey).flatMap(UserRole.init(rawValue:))
    }
}

/// The one free sealed photo a new user can take before choosing a plan.
/// Kept as a flag rather than a photo count, so deleting the photo does not hand out another.
enum FreeProof {
    static let usedKey = "freeProofUsed_v1"

    static var isUsed: Bool { UserDefaults.standard.bool(forKey: usedKey) }

    static func markUsed() { UserDefaults.standard.set(true, forKey: usedKey) }

    /// Developer switch in Settings.
    static func reset() { UserDefaults.standard.removeObject(forKey: usedKey) }

    /// True when this person may take a photo right now without a plan.
    static func allowsCapture(plan: Plan?) -> Bool {
        plan != nil || !isUsed
    }
}
