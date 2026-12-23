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
    /// No room list at all: just take pictures, and file them under a room later if wanted.
    case freeform
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wholeProperty: L("scope.whole")
        case .specificArea: L("scope.area")
        case .freeform: L("scope.free")
        }
    }

    var subtitle: String {
        switch self {
        case .wholeProperty: L("scope.whole.sub")
        case .specificArea: L("scope.area.sub")
        case .freeform: L("scope.free.sub")
        }
    }

    var symbol: String {
        switch self {
        case .wholeProperty: "house.fill"
        case .specificArea: "scope"
        case .freeform: "camera.viewfinder"
        }
    }
}

/// Organizes rooms into primary interior rooms vs. secondary / other areas (keys, meters, exterior, etc.).
enum RoomCategory: String, Codable, CaseIterable, Identifiable {
    case core, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .core: L("roomcat.core")
        case .other: L("roomcat.other")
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
    // Core Rooms
    case entrance, living, bedroom, kitchen, bathroom, dining, hallway, floors
    // Other Areas
    case balcony, exterior, garage, pool, laundry, meters, keys, appliances, storage

    var id: String { rawValue }
    var key: String { "room.\(rawValue)" }

    /// Every template has a key in Localizable.xcstrings ("room.<name>").
    var hasCatalogKey: Bool { true }

    var category: RoomCategory {
        switch self {
        case .entrance, .living, .bedroom, .kitchen, .bathroom, .dining, .hallway, .floors:
            return .core
        case .balcony, .exterior, .garage, .pool, .laundry, .meters, .keys, .appliances, .storage:
            return .other
        }
    }

    static var coreDefaults: [RoomTemplate] {
        [.entrance, .living, .bedroom, .kitchen, .bathroom]
    }

    /// One-tap turnover checklist: the seven areas a changeover has to cover, in walking order.
    static var quickTurnover: [RoomTemplate] {
        [.kitchen, .bathroom, .bedroom, .living, .floors, .appliances, .exterior]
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
        case .floors: "Floors & Walls"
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
        case .floors: "square.split.bottomrightquarter"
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
            return [L("shot.counters"), L("shot.stove_oven"), L("shot.fridge"), L("shot.sink_pipes"), L("shot.floor")]
        case .bathroom:
            return [L("shot.shower_tub"), L("shot.vanity_mirror"), L("shot.toilet"), L("shot.tiles"), L("shot.floor")]
        case .bedroom:
            return [L("shot.wide_room"), L("shot.bed_mattress"), L("shot.walls"), L("shot.closet"), L("shot.floor")]
        case .living:
            return [L("shot.wide_corners"), L("shot.sofa_seating"), L("shot.tv_media"), L("shot.walls"), L("shot.floor")]
        case .entrance:
            return [L("shot.front_door"), L("shot.lock_frame"), L("shot.entry_floor"), L("shot.walls")]
        case .dining:
            return [L("shot.table_chairs"), L("shot.light_fixture"), L("shot.walls"), L("shot.floor")]
        case .floors:
            return [L("shot.floor"), L("shot.walls"), L("shot.walls_trim"), L("shot.doors")]
        case .hallway:
            return [L("shot.full_view"), L("shot.walls_trim"), L("shot.floor"), L("shot.doors")]
        case .keys:
            return [L("shot.key_set"), L("shot.lockbox"), L("shot.access_cards"), L("shot.handover")]
        case .meters:
            return [L("shot.electric_meter"), L("shot.water_meter"), L("shot.gas_meter"), L("shot.thermostat")]
        case .balcony, .exterior:
            return [L("shot.wide_view"), L("shot.railings_fence"), L("shot.furniture"), L("shot.deck_ground")]
        case .garage:
            return [L("shot.door_opener"), L("shot.floor_surface"), L("shot.walls"), L("shot.parking_spot")]
        case .pool:
            return [L("shot.water_deck"), L("shot.gate_cover"), L("shot.controls"), L("shot.furniture")]
        case .laundry:
            return [L("shot.washer"), L("shot.dryer"), L("shot.hoses_floor"), L("shot.controls")]
        case .appliances:
            return [L("shot.front_view"), L("shot.interior"), L("shot.screen_dials"), L("shot.model_tag")]
        case .storage:
            return [L("shot.inside_wide"), L("shot.shelves"), L("shot.door"), L("shot.floor")]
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
    /// Guest name or booking reference for this stay. Optional; used for folder names and the report cover.
    var guestLabel: String = ""
    /// Made by the camera itself for pictures taken without setting anything up. Never counts as a property.
    var isQuickCapture: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \Room.stay) var rooms: [Room] = []
    @Relationship(deleteRule: .cascade, inverse: \Capture.stay) var captures: [Capture] = []

    init(name: String, type: StayType, role: StayRole, scope: CaptureScope = .wholeProperty, checkIn: Date, checkOut: Date, guestLabel: String = "") {
        self.name = name
        self.guestLabel = guestLabel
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

    /// Free-form captures: taken without a room, or whose room was removed. Oldest first.
    func unfiledCaptures(phase: Phase? = nil) -> [Capture] {
        captures
            .filter { $0.room == nil && (phase == nil || $0.phase == phase) }
            .sorted { $0.capturedAt < $1.capturedAt }
    }

    /// Rooms this home really has. Skipped rooms stay in the list but never count as missing.
    var activeRooms: [Room] { orderedRooms.filter { !$0.skipped } }

    /// The next room that still needs a picture. Nil when every room is done or skipped.
    func nextOpenRoom(for phase: Phase, after current: Room? = nil) -> Room? {
        let rooms = activeRooms
        let start = current.flatMap { room in rooms.firstIndex { $0.id == room.id } }.map { $0 + 1 } ?? 0
        let rotated = Array(rooms[start...]) + Array(rooms[..<start])
        return rotated.first { room in
            room.id != current?.id && !captures.contains { $0.room?.id == room.id && $0.phase == phase }
        }
    }

    func capturedRoomCount(for phase: Phase) -> Int {
        activeRooms.filter { room in captures.contains { $0.room?.id == room.id && $0.phase == phase } }.count
    }

    func capturedRoomCount(for phase: Phase, category: RoomCategory) -> Int {
        rooms(in: category).filter { !$0.skipped }.filter { room in captures.contains { $0.room?.id == room.id && $0.phase == phase } }.count
    }

    /// Days remaining in the standard 14-day dispute / claim window after check-out (nil if not a past stay or expired).
    func claimWindowDaysRemaining(at date: Date = .now, windowDays: Int = 14) -> Int? {
        guard bucket(at: date) == .past else { return nil }
        let cal = Calendar.current
        let elapsed = cal.dateComponents([.day], from: cal.startOfDay(for: checkOut), to: cal.startOfDay(for: date)).day ?? 0
        let remaining = windowDays - elapsed
        return remaining > 0 ? remaining : nil
    }

    /// The two claim deadlines counted from check-out: the short guest claim window and the longer
    /// host damage-protection deadline. Wording stays generic on purpose; no platform is named.
    enum ClaimDeadline: Int, CaseIterable {
        case guestWindow = 14
        case hostProtection = 30

        var labelKey: String {
            switch self {
            case .guestWindow: "deadline.guest"
            case .hostProtection: "deadline.host"
            }
        }
    }

    func daysRemaining(for deadline: ClaimDeadline, at date: Date = .now) -> Int? {
        claimWindowDaysRemaining(at: date, windowDays: deadline.rawValue)
    }

    /// Deadlines still open for this stay, shortest first.
    func openDeadlines(at date: Date = .now) -> [(deadline: ClaimDeadline, days: Int)] {
        ClaimDeadline.allCases.compactMap { deadline in
            daysRemaining(for: deadline, at: date).map { (deadline, $0) }
        }
    }

    /// Folder name used in exports: "2026-12-13_GuestName" (date of check-in, then the guest or reference label).
    var exportFolderName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let label = guestLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = label.isEmpty ? name : label
        let allowed = CharacterSet.alphanumerics
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? String($0) : "-" }.joined()
        let collapsed = cleaned.split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
        return formatter.string(from: checkIn) + "_" + (collapsed.isEmpty ? "Stay" : collapsed)
    }

    /// Sealed captures in seal order, the order of the hash chain.
    var chain: [Capture] {
        captures.filter { !$0.imported }.sorted { $0.sequence < $1.sequence }
    }

    /// What a camera opened today should be recording: the state on leaving once check-out day has come.
    func suggestedPhase(at date: Date = .now) -> Phase {
        guard !isQuickCapture else { return .checkIn }
        let calendar = Calendar.current
        let leaving = calendar.startOfDay(for: date) >= calendar.startOfDay(for: checkOut)
        return leaving && !calendar.isDate(checkIn, inSameDayAs: checkOut) ? .checkOut : .checkIn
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
    /// This home does not have the room, or the user does not want it. It stops counting as missing.
    var skipped: Bool = false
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
        template?.suggestedShots ?? [L("shot.wide"), L("shot.mid"), L("shot.details"), L("shot.close_up")]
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

    // Verification signals added in build 2. All optional so earlier captures keep loading.
    /// File name of the untouched original (the camera's own bytes, never re-encoded). Nil for older captures.
    var originalFileName: String?
    /// SHA-256 of the untouched original file.
    var originalHash: String?
    var originalByteCount: Int?
    /// "network" when the clock agreed with a network time check in this boot session, otherwise "device".
    var timeSourceRaw: String?
    /// Device clock minus network time in seconds at the last check (nil when never checked).
    var clockOffsetSeconds: Double?
    /// True when the wall clock ran backwards against the monotonic uptime counter during the session.
    var clockRollbackDetected: Bool = false
    var pitchDegrees: Double?
    var rollDegrees: Double?
    /// Reverse-geocoded street and city, when the device was online.
    var placeLabel: String?
    var lensLabel: String?
    var isoValue: Double?
    var exposureSeconds: Double?
    var pixelWidth: Int?
    var pixelHeight: Int?
    /// One camera session (one walkthrough) and the position of this shot inside it.
    var sessionID: String?
    var sessionShot: Int?
    /// Seal format: 1 covers the original fields, 2 also covers the signals above, 3 adds the length of a video.
    var sealVersion: Int = 1

    // Added in 1.1. All optional or defaulted so earlier captures keep loading.
    /// Length of a video in seconds. `capturedAt` is its first frame.
    var durationSeconds: Double?
    /// A copy of the video with a running clock on every frame. Made after sealing; the sealed file is the untouched recording.
    var stampedFileName: String?
    var stampedHash: String?
    /// True when the stamp could not be drawn on the proof copy, so nothing ever claims a stamp that is not there.
    var stampFailed: Bool = false
    /// Set when the app was interrupted before sealing and finished the job later.
    var recoveredAt: Date?
    /// A copy is still owed to the Photos library.
    var photosPending: Bool = false
    var photosSavedAt: Date?
    // Claim details for a damaged item. Like notes, they are not part of the seal.
    var damageItem: String = ""
    var damagePurchased: String = ""
    var damageCost: String = ""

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

    /// True for photos and videos taken inside the app's camera. Imports are never live.
    var capturedLive: Bool { !imported }

    var timeIsNetworkVerified: Bool { timeSourceRaw == "network" && !clockRollbackDetected }

    var originalURL: URL? { originalFileName.map { EvidenceStore.shared.url(for: $0) } }

    /// The file to hand over as the untouched original: the raw sensor file when it exists,
    /// otherwise the stored file (videos, imports and captures made before build 2).
    var bestOriginalFileName: String { originalFileName ?? fileName }

    var fileURL: URL { EvidenceStore.shared.url(for: fileName) }

    var stampedURL: URL? { stampedFileName.map { EvidenceStore.shared.url(for: $0) } }

    /// What people should see and send first: the time-stamped copy when there is one.
    var presentationURL: URL { stampedURL ?? fileURL }

    /// Name for lists: the room, or "Free-form" when it was taken without one.
    var placeTitle: String { room?.displayName ?? L("capture.free") }

    /// "Sofa, IKEA Ektorp · 2023-05 · 450 EUR", or empty when nothing was filled in.
    var damageSummary: String {
        [damageItem, damagePurchased, damageCost]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
