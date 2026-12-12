import Foundation
import SwiftData
import SwiftUI

enum StayType: String, Codable, CaseIterable, Identifiable {
    case hotel, rental, inn
    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .hotel: "stay.type.hotel"
        case .rental: "stay.type.rental"
        case .inn: "stay.type.inn"
        }
    }
    var labelKey: String { "stay.type.\(rawValue)" }
    var symbol: String {
        switch self {
        case .hotel: "bed.double"
        case .rental: "house"
        case .inn: "building.2"
        }
    }
}

enum StayRole: String, Codable, CaseIterable, Identifiable {
    case guest, host, tenant, landlord
    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .guest: "role.guest"
        case .host: "role.host"
        case .tenant: "role.tenant"
        case .landlord: "role.landlord"
        }
    }
    var labelKey: String { "role.\(rawValue)" }
}

/// Whether the user is documenting a full property or one focused area / spot check.
enum CaptureScope: String, Codable, CaseIterable, Identifiable {
    case wholeProperty, specificArea
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wholeProperty: "Whole Property"
        case .specificArea: "Specific Area"
        }
    }

    var subtitle: String {
        switch self {
        case .wholeProperty: "Full room-by-room checklist"
        case .specificArea: "One focused room, space, or item"
        }
    }

    var symbol: String {
        switch self {
        case .wholeProperty: "house.fill"
        case .specificArea: "scope"
        }
    }
}

/// Organizes rooms into primary interior rooms vs. secondary / other areas (keys, meters, exterior, etc.).
enum RoomCategory: String, Codable, CaseIterable, Identifiable {
    case core, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .core: "Core Rooms"
        case .other: "Other Areas"
        }
    }

    var symbol: String {
        switch self {
        case .core: "square.grid.2x2"
        case .other: "sparkles.rectangle.stack"
        }
    }
}

enum Phase: String, Codable, CaseIterable, Identifiable {
    case checkIn, checkOut, incident
    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .checkIn: "checklist.checkin"
        case .checkOut: "checklist.checkout"
        case .incident: "timeline.incident"
        }
    }
    var labelKey: String {
        switch self {
        case .checkIn: "checklist.checkin"
        case .checkOut: "checklist.checkout"
        case .incident: "timeline.incident"
        }
    }
    var tint: Color {
        switch self {
        case .checkIn: BC.Color.sealed
        case .checkOut: BC.Color.brand
        case .incident: BC.Color.warning
        }
    }
}

enum CaptureKind: String, Codable {
    case photo, video
}

/// Built-in room & area templates split into Core Rooms and Other Areas.
enum RoomTemplate: String, CaseIterable, Identifiable {
    // Core Rooms (first 5 have full 52-language keys in Localizable.xcstrings)
    case entrance, living, bedroom, kitchen, bathroom, dining, hallway
    // Other Areas
    case balcony, exterior, garage, pool, laundry, meters, keys, appliances, storage

    var id: String { rawValue }
    var key: String { "room.\(rawValue)" }

    var hasCatalogKey: Bool {
        switch self {
        case .entrance, .living, .bedroom, .kitchen, .bathroom: return true
        default: return false
        }
    }

    var category: RoomCategory {
        switch self {
        case .entrance, .living, .bedroom, .kitchen, .bathroom, .dining, .hallway:
            return .core
        case .balcony, .exterior, .garage, .pool, .laundry, .meters, .keys, .appliances, .storage:
            return .other
        }
    }

    static var coreDefaults: [RoomTemplate] {
        [.entrance, .living, .bedroom, .kitchen, .bathroom]
    }

    static var coreTemplates: [RoomTemplate] {
        allCases.filter { $0.category == .core }
    }

    static var otherTemplates: [RoomTemplate] {
        allCases.filter { $0.category == .other }
    }

    var fallbackTitle: String {
        switch self {
        case .entrance: "Entrance"
        case .living: "Living room"
        case .bedroom: "Bedroom"
        case .kitchen: "Kitchen"
        case .bathroom: "Bathroom"
        case .dining: "Dining Room"
        case .hallway: "Hallway"
        case .balcony: "Balcony / Patio"
        case .exterior: "Exterior / Yard"
        case .garage: "Garage / Parking"
        case .pool: "Pool / Hot Tub"
        case .laundry: "Laundry"
        case .meters: "Utility Meters"
        case .keys: "Keys & Lockbox"
        case .appliances: "Appliances"
        case .storage: "Closet / Storage"
        }
    }

    var localizedTitle: String {
        hasCatalogKey ? L(key) : fallbackTitle
    }

    var symbol: String {
        switch self {
        case .entrance: "door.left.hand.open"
        case .living: "sofa"
        case .bedroom: "bed.double"
        case .kitchen: "fork.knife"
        case .bathroom: "shower"
        case .dining: "chair.lounge"
        case .hallway: "rectangle.split.3x1"
        case .balcony: "sun.horizon"
        case .exterior: "tree"
        case .garage: "car"
        case .pool: "drop.fill"
        case .laundry: "washer"
        case .meters: "gauge.with.dots.needle.33percent"
        case .keys: "key.fill"
        case .appliances: "refrigerator"
        case .storage: "shippingbox"
        }
    }

    /// Context-aware guided shot angles tailored to each space type.
    var suggestedShots: [String] {
        switch self {
        case .kitchen:
            return ["Counters", "Stove & Oven", "Fridge", "Sink & Pipes", "Floor"]
        case .bathroom:
            return ["Shower / Tub", "Vanity & Mirror", "Toilet", "Tiles", "Floor"]
        case .bedroom:
            return ["Wide Room", "Bed & Mattress", "Walls", "Closet", "Floor"]
        case .living:
            return ["Wide Corners", "Sofa & Seating", "TV & Media", "Walls", "Floor"]
        case .entrance:
            return ["Front Door", "Lock & Frame", "Entry Floor", "Walls"]
        case .dining:
            return ["Table & Chairs", "Light Fixture", "Walls", "Floor"]
        case .hallway:
            return ["Full View", "Walls & Trim", "Floor", "Doors"]
        case .keys:
            return ["Key Set", "Lockbox", "Access Cards", "Handover"]
        case .meters:
            return ["Electric Meter", "Water Meter", "Gas Meter", "Thermostat"]
        case .balcony, .exterior:
            return ["Wide View", "Railings / Fence", "Furniture", "Deck / Ground"]
        case .garage:
            return ["Door & Opener", "Floor Surface", "Walls", "Parking Spot"]
        case .pool:
            return ["Water & Deck", "Gate / Cover", "Controls", "Furniture"]
        case .laundry:
            return ["Washer", "Dryer", "Hoses & Floor", "Controls"]
        case .appliances:
            return ["Front View", "Interior", "Screen / Dials", "Model Tag"]
        case .storage:
            return ["Inside Wide", "Shelves", "Door", "Floor"]
        }
    }
}

/// Curated SF Symbols for user-created custom rooms / areas.
enum CustomAreaIcons {
    static let all: [String] = [
        "square.dashed",
        "key.fill",
        "gauge.with.dots.needle.33percent",
        "sun.horizon",
        "car",
        "tree",
        "washer",
        "refrigerator",
        "tv",
        "flame",
        "thermometer.medium",
        "wrench.and.screwdriver",
        "exclamationmark.triangle",
        "shippingbox"
    ]
}

@Model
final class Stay {
    var id: UUID = UUID()
    var name: String = ""
    var typeRaw: String = StayType.rental.rawValue
    var roleRaw: String = StayRole.guest.rawValue
    var scopeRaw: String = CaptureScope.wholeProperty.rawValue
    var checkIn: Date = Date()
    var checkOut: Date = Date().addingTimeInterval(3 * 86_400)
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \Room.stay) var rooms: [Room] = []
    @Relationship(deleteRule: .cascade, inverse: \Capture.stay) var captures: [Capture] = []

    init(name: String, type: StayType, role: StayRole, scope: CaptureScope = .wholeProperty, checkIn: Date, checkOut: Date) {
        self.name = name
        self.typeRaw = type.rawValue
        self.roleRaw = role.rawValue
        self.scopeRaw = scope.rawValue
        self.checkIn = checkIn
        self.checkOut = checkOut
    }

    var type: StayType {
        get { StayType(rawValue: typeRaw) ?? .rental }
        set { typeRaw = newValue.rawValue }
    }

    var role: StayRole {
        get { StayRole(rawValue: roleRaw) ?? .guest }
        set { roleRaw = newValue.rawValue }
    }

    var scope: CaptureScope {
        get { CaptureScope(rawValue: scopeRaw) ?? .wholeProperty }
        set { scopeRaw = newValue.rawValue }
    }

    var orderedRooms: [Room] { rooms.sorted { $0.order < $1.order } }
    var coreRooms: [Room] { orderedRooms.filter { $0.category == .core } }
    var otherRooms: [Room] { orderedRooms.filter { $0.category == .other } }

    func rooms(in category: RoomCategory) -> [Room] {
        orderedRooms.filter { $0.category == category }
    }

    func captures(in room: Room, phase: Phase) -> [Capture] {
        captures.filter { $0.room?.id == room.id && $0.phase == phase }.sorted { $0.capturedAt < $1.capturedAt }
    }

    func capturedRoomCount(for phase: Phase) -> Int {
        rooms.filter { room in captures.contains { $0.room?.id == room.id && $0.phase == phase } }.count
    }

    func capturedRoomCount(for phase: Phase, category: RoomCategory) -> Int {
        rooms(in: category).filter { room in captures.contains { $0.room?.id == room.id && $0.phase == phase } }.count
    }

    /// Days remaining in the standard 14-day dispute / claim window after check-out (nil if not a past stay or expired).
    func claimWindowDaysRemaining(at date: Date = .now, windowDays: Int = 14) -> Int? {
        guard bucket(at: date) == .past else { return nil }
        let cal = Calendar.current
        let elapsed = cal.dateComponents([.day], from: cal.startOfDay(for: checkOut), to: cal.startOfDay(for: date)).day ?? 0
        let remaining = windowDays - elapsed
        return remaining > 0 ? remaining : nil
    }

    /// Sealed captures in seal order, the order of the hash chain.
    var chain: [Capture] {
        captures.filter { !$0.imported }.sorted { $0.sequence < $1.sequence }
    }

    enum Bucket { case now, upcoming, past }
    func bucket(at date: Date = .now) -> Bucket {
        let calendar = Calendar.current
        if calendar.startOfDay(for: date) > calendar.startOfDay(for: checkOut) { return .past }
        if calendar.startOfDay(for: date) < calendar.startOfDay(for: checkIn) { return .upcoming }
        return .now
    }
}

@Model
final class Room {
    var id: UUID = UUID()
    /// A RoomTemplate key ("room.kitchen") or nil for a custom room.
    var templateKey: String?
    var customName: String?
    var customSymbol: String? = nil
    var categoryRaw: String = RoomCategory.core.rawValue
    var order: Int = 0
    var stay: Stay?

    init(template: RoomTemplate, order: Int) {
        self.templateKey = template.key
        self.categoryRaw = template.category.rawValue
        self.order = order
    }

    init(customName: String, category: RoomCategory = .other, symbol: String? = nil, order: Int) {
        self.customName = customName
        self.customSymbol = symbol
        self.categoryRaw = category.rawValue
        self.order = order
    }

    var template: RoomTemplate? { RoomTemplate.allCases.first { $0.key == templateKey } }

    var category: RoomCategory {
        get {
            if let explicit = RoomCategory(rawValue: categoryRaw) {
                return explicit
            }
            return template?.category ?? .core
        }
        set { categoryRaw = newValue.rawValue }
    }

    /// Display name in the current language.
    var displayName: String {
        if let customName { return customName }
        if let template { return template.localizedTitle }
        if let templateKey { return L(templateKey) }
        return ""
    }

    func displayName(bundle: Bundle) -> String {
        if let customName { return customName }
        if let template, !template.hasCatalogKey { return template.fallbackTitle }
        if let templateKey { return bundle.localizedString(forKey: templateKey, value: nil, table: nil) }
        return ""
    }

    var symbol: String { customSymbol ?? template?.symbol ?? "square.dashed" }

    var suggestedShots: [String] {
        template?.suggestedShots ?? ["Wide", "Mid", "Details", "Close-up"]
    }
}

@Model
final class Capture {
    var id: UUID = UUID()
    var phaseRaw: String = Phase.checkIn.rawValue
    var kindRaw: String = CaptureKind.photo.rawValue
    /// File name inside the evidence folder. The original bytes are never edited.
    var fileName: String = ""
    var byteCount: Int = 0
    /// Position in the stay's hash chain (1, 2, 3 ...). 0 for imported pictures.
    var sequence: Int = 0
    var fileHash: String = ""
    var previousSeal: String = ""
    var seal: String = ""
    var capturedAt: Date = Date()
    var systemUptime: Double = 0
    var timeZoneID: String = TimeZone.current.identifier
    var latitude: Double?
    var longitude: Double?
    var altitude: Double?
    var horizontalAccuracy: Double?
    var heading: Double?
    var deviceModel: String = ""
    var systemVersion: String = ""
    var appVersion: String = ""
    var imported: Bool = false
    var newDamage: Bool = false
    var note: String = ""
    var stay: Stay?
    var room: Room?

    init(phase: Phase, kind: CaptureKind) {
        self.phaseRaw = phase.rawValue
        self.kindRaw = kind.rawValue
    }

    var phase: Phase {
        get { Phase(rawValue: phaseRaw) ?? .checkIn }
        set { phaseRaw = newValue.rawValue }
    }

    var kind: CaptureKind { CaptureKind(rawValue: kindRaw) ?? .photo }

    var hasLocation: Bool { latitude != nil && longitude != nil }

    var fileURL: URL { EvidenceStore.shared.url(for: fileName) }
}
