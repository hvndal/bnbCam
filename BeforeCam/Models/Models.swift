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

/// Built-in room names. A custom room stores its own name instead of a key.
enum RoomTemplate: String, CaseIterable, Identifiable {
    case entrance, living, bedroom, kitchen, bathroom
    var id: String { rawValue }
    var key: String { "room.\(rawValue)" }
    var symbol: String {
        switch self {
        case .entrance: "door.left.hand.open"
        case .living: "sofa"
        case .bedroom: "bed.double"
        case .kitchen: "fork.knife"
        case .bathroom: "shower"
        }
    }
}

@Model
final class Stay {
    var id: UUID = UUID()
    var name: String = ""
    var typeRaw: String = StayType.rental.rawValue
    var roleRaw: String = StayRole.guest.rawValue
    var checkIn: Date = Date()
    var checkOut: Date = Date().addingTimeInterval(3 * 86_400)
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \Room.stay) var rooms: [Room] = []
    @Relationship(deleteRule: .cascade, inverse: \Capture.stay) var captures: [Capture] = []

    init(name: String, type: StayType, role: StayRole, checkIn: Date, checkOut: Date) {
        self.name = name
        self.typeRaw = type.rawValue
        self.roleRaw = role.rawValue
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

    var orderedRooms: [Room] { rooms.sorted { $0.order < $1.order } }

    func captures(in room: Room, phase: Phase) -> [Capture] {
        captures.filter { $0.room?.id == room.id && $0.phase == phase }.sorted { $0.capturedAt < $1.capturedAt }
    }

    func capturedRoomCount(for phase: Phase) -> Int {
        rooms.filter { room in captures.contains { $0.room?.id == room.id && $0.phase == phase } }.count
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
    var order: Int = 0
    var stay: Stay?

    init(template: RoomTemplate, order: Int) {
        self.templateKey = template.key
        self.order = order
    }

    init(customName: String, order: Int) {
        self.customName = customName
        self.order = order
    }

    var template: RoomTemplate? { RoomTemplate.allCases.first { $0.key == templateKey } }

    /// Display name in the current language.
    var displayName: String {
        if let customName { return customName }
        if let templateKey { return String(localized: String.LocalizationValue(templateKey)) }
        return ""
    }

    func displayName(bundle: Bundle) -> String {
        if let customName { return customName }
        if let templateKey { return bundle.localizedString(forKey: templateKey, value: nil, table: nil) }
        return ""
    }

    var symbol: String { template?.symbol ?? "square.dashed" }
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
