import PhotosUI
import SwiftData
import SwiftUI

struct StayDetailView: View {
    @Bindable var stay: Stay
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SubscriptionStore

    @State private var phase: Phase = .checkIn
    @State private var areaCategory: RoomCategory = .core
    @State private var captureTarget: CaptureTarget?
    @State private var showingAddArea = false
    @State private var newAreaName = ""
    @State private var newAreaCategory: RoomCategory = .other
    @State private var newAreaSymbol = CustomAreaIcons.all[0]
    @State private var confirmDelete = false
    @State private var importRoom: Room?
    @State private var importItems: [PhotosPickerItem] = []
    @State private var showingImport = false

    struct CaptureTarget: Identifiable {
        let id = UUID()
        let phase: Phase
        let room: Room?
    }

    private var visibleRooms: [Room] {
        stay.rooms(in: areaCategory)
    }

    private var quickAddOtherTemplates: [RoomTemplate] {
        let existingKeys = Set(stay.rooms.compactMap(\.templateKey))
        return RoomTemplate.otherTemplates.filter { !existingKeys.contains($0.key) }
    }

    var body: some View {
        List {
            Section {
                header
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker(L("checklist.checkin"), selection: $phase) {
                    Text(verbatim: L("checklist.checkin")).tag(Phase.checkIn)
                    Text(verbatim: L("checklist.checkout")).tag(Phase.checkOut)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .onChange(of: phase) { _, _ in Haptics.selection() }

                progressCard
            }

            // Core Rooms | Other Areas Tab Switcher
            Section {
                Picker("Area category", selection: $areaCategory) {
                    ForEach(RoomCategory.allCases) { cat in
                        Text(verbatim: "\(cat.title) (\(stay.rooms(in: cat).count))").tag(cat)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .onChange(of: areaCategory) { _, _ in Haptics.selection() }

                if visibleRooms.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: areaCategory == .other ? "No other areas added yet" : "No core rooms in this stay")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(BC.Color.labelSecondary)
                        Text(verbatim: areaCategory == .other
                             ? "Tap a quick-add area below for keys, meters, patio, garage, or any custom area."
                             : "Tap Add Area below to include rooms.")
                            .font(.caption)
                            .foregroundStyle(BC.Color.labelTertiary)
                    }
                    .padding(.vertical, 6)
                } else {
                    ForEach(visibleRooms) { room in
                        RoomRow(stay: stay, room: room, phase: phase) {
                            Haptics.tap()
                            captureTarget = CaptureTarget(phase: phase, room: room)
                        }
                        .contextMenu {
                            Button {
                                importRoom = room
                                showingImport = true
                            } label: { Label(L("action.importPhotos"), systemImage: "photo.badge.plus") }
                        }
                    }
                    .onDelete(perform: deleteVisibleRooms)
                }

                if areaCategory == .other && !quickAddOtherTemplates.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickAddOtherTemplates) { template in
                                Button {
                                    addTemplateArea(template)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "plus")
                                            .font(.caption2.weight(.bold))
                                        Image(systemName: template.symbol)
                                            .font(.caption)
                                        Text(verbatim: template.fallbackTitle)
                                            .font(.caption.weight(.semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(BC.Color.brand)
                                    .background(BC.Color.brandSoft, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Button {
                    Haptics.selection()
                    newAreaCategory = areaCategory
                    newAreaSymbol = areaCategory == .other ? CustomAreaIcons.all[1] : CustomAreaIcons.all[0]
                    showingAddArea = true
                } label: {
                    Label(areaCategory == .other ? "Add Other Area" : L("room.add"), systemImage: "plus")
                }
            }

            Section {
                Button {
                    Haptics.tap()
                    captureTarget = CaptureTarget(phase: .incident, room: nextRoom ?? stay.orderedRooms.first)
                } label: {
                    Label(L("timeline.incident"), systemImage: "exclamationmark.triangle")
                }
                .disabled(stay.rooms.isEmpty)
                NavigationLink { CompareView(stay: stay) } label: {
                    Label(L("compare.title"), systemImage: "rectangle.split.2x1")
                }
                NavigationLink { ExportView(stay: stay) } label: {
                    Label(L("export.title"), systemImage: "square.and.arrow.up")
                }
            }

            Section {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(L("stay.delete"), systemImage: "trash")
                }
            }
        }
        .navigationTitle(stay.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Haptics.tap()
                captureTarget = CaptureTarget(phase: phase, room: nextRoom)
            } label: {
                Label(phase == .checkIn ? L("checklist.checkin") : L("checklist.checkout"), systemImage: "camera.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, BC.Space.md)
            .padding(.bottom, BC.Space.xs)
            .disabled(stay.rooms.isEmpty)
        }
        .onAppear {
            if stay.bucket() == .past || stay.capturedRoomCount(for: .checkIn) == stay.rooms.count && !stay.rooms.isEmpty && Date() > stay.checkOut.addingTimeInterval(-86_400) {
                phase = .checkOut
            }
            if stay.coreRooms.isEmpty && !stay.otherRooms.isEmpty {
                areaCategory = .other
            }
        }
        .fullScreenCover(item: $captureTarget) { target in
            CaptureView(stay: stay, phase: target.phase, startRoom: target.room)
                .environmentObject(store)
        }
        .sheet(isPresented: $showingAddArea) {
            addAreaSheet
        }
        .confirmationDialog(L("stay.delete"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("stay.delete"), role: .destructive, action: deleteStay)
        } message: {
            Text(verbatim: L("stay.delete.message"))
        }
        .photosPicker(isPresented: $showingImport, selection: $importItems, maxSelectionCount: 20, matching: .images)
        .onChange(of: importItems) { _, items in
            guard !items.isEmpty, let room = importRoom else { return }
            Task { await importPhotos(items, room: room) }
        }
    }

    private var header: some View {
        HStack(spacing: BC.Space.sm) {
            Image(systemName: stay.scope == .specificArea ? "scope" : stay.type.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(BC.Color.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: stay.name).font(.title3.bold())
                    if stay.scope == .specificArea {
                        StatusPill(verbatim: "Specific Area", tone: .brand)
                    }
                }
                Text(verbatim: "\(L(stay.type.labelKey)) · \(L(stay.role.labelKey))")
                    .font(.subheadline)
                    .foregroundStyle(BC.Color.labelSecondary)
                Text(verbatim: Formatters.dateRange(stay.checkIn, stay.checkOut))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelTertiary)
                if let daysLeft = stay.claimWindowDaysRemaining() {
                    StatusPill(verbatim: "\(daysLeft)d left in 14-day claim window", systemImage: "clock.badge.exclamationmark", tone: .warning)
                        .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(.vertical, BC.Space.xs)
    }

    /// Circular progress ring tracking the active category (Core Rooms vs Other Areas) cleanly.
    private var progressCard: some View {
        let roomsInCat = visibleRooms
        let captured = stay.capturedRoomCount(for: phase, category: areaCategory)
        let total = max(roomsInCat.count, 1)
        let fraction = roomsInCat.isEmpty ? 0.0 : Double(captured) / Double(total)
        return HStack(spacing: BC.Space.md) {
            ZStack {
                Circle()
                    .stroke(BC.Color.bgGrouped, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(phase.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(BC.Motion.gentleSpring, value: fraction)
                Text(verbatim: "\(captured)/\(roomsInCat.count)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(BC.Color.labelPrimary)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "\(areaCategory.title) · \(progressText(captured: captured, total: roomsInCat.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: L("capture.hint.corners"))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private var addAreaSheet: some View {
        NavigationStack {
            Form {
                Section("Area Details") {
                    TextField("Area name (e.g. Lockbox, Balcony, Suite 2B)", text: $newAreaName)
                        .textInputAutocapitalization(.words)
                    Picker("Category", selection: $newAreaCategory) {
                        ForEach(RoomCategory.allCases) { cat in
                            Text(verbatim: cat.title).tag(cat)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                        ForEach(CustomAreaIcons.all, id: \.self) { symbol in
                            let active = newAreaSymbol == symbol
                            Button {
                                Haptics.selection()
                                newAreaSymbol = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .foregroundStyle(active ? .white : BC.Color.labelPrimary)
                                    .frame(width: 40, height: 40)
                                    .background(active ? BC.Color.brand : BC.Color.bgGrouped, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle("Add Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("action.cancel")) {
                        newAreaName = ""
                        showingAddArea = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("action.add")) {
                        addCustomArea()
                        showingAddArea = false
                    }
                    .disabled(newAreaName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var nextRoom: Room? {
        visibleRooms.first { stay.captures(in: $0, phase: phase).isEmpty }
            ?? visibleRooms.first
            ?? stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty }
            ?? stay.orderedRooms.first
    }

    private func addTemplateArea(_ template: RoomTemplate) {
        let room = Room(template: template, order: (stay.rooms.map(\.order).max() ?? -1) + 1)
        modelContext.insert(room)
        room.stay = stay
        try? modelContext.save()
        Haptics.success()
    }

    private func addCustomArea() {
        let trimmed = newAreaName.trimmingCharacters(in: .whitespacesAndNewlines)
        newAreaName = ""
        guard !trimmed.isEmpty else { return }
        let room = Room(
            customName: trimmed,
            category: newAreaCategory,
            symbol: newAreaSymbol,
            order: (stay.rooms.map(\.order).max() ?? -1) + 1
        )
        modelContext.insert(room)
        room.stay = stay
        areaCategory = newAreaCategory
        try? modelContext.save()
        Haptics.success()
    }

    private func deleteVisibleRooms(at offsets: IndexSet) {
        let rooms = visibleRooms
        for index in offsets {
            let room = rooms[index]
            for capture in stay.captures where capture.room?.id == room.id {
                capture.room = nil
            }
            modelContext.delete(room)
        }
        try? modelContext.save()
    }

    private func deleteStay() {
        ReminderScheduler.cancel(for: stay.id)
        for capture in stay.captures { EvidenceStore.shared.delete(fileName: capture.fileName) }
        modelContext.delete(stay)
        try? modelContext.save()
        Haptics.warning()
        dismiss()
    }

    private func importPhotos(_ items: [PhotosPickerItem], room: Room) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let takenAt = ImageMetadata.captureDate(of: data)
            _ = try? CaptureRecorder.importPhoto(data, takenAt: takenAt, stay: stay, room: room, phase: phase, in: modelContext)
        }
        importItems = []
        Haptics.success()
    }
}

private struct RoomRow: View {
    let stay: Stay
    let room: Room
    let phase: Phase
    var onCapture: () -> Void

    var body: some View {
        let captures = stay.captures(in: room, phase: phase)
        HStack(spacing: BC.Space.sm) {
            Image(systemName: room.symbol)
                .frame(width: 38, height: 38)
                .foregroundStyle(captures.isEmpty ? BC.Color.labelSecondary : BC.Color.sealed)
                .background(captures.isEmpty ? BC.Color.bgGrouped : BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: room.displayName).font(.body.weight(.medium))
                if captures.isEmpty {
                    Text(verbatim: L("room.notCaptured")).font(.caption).foregroundStyle(BC.Color.labelTertiary)
                } else if captures.allSatisfy(\.imported) {
                    StatusPill(verbatim: L("seal.imported"), systemImage: "exclamationmark.triangle", tone: .warning)
                } else {
                    StatusPill(verbatim: L("seal.sealed"), systemImage: "checkmark.shield.fill", tone: .sealed)
                }
            }
            Spacer()
            HStack(spacing: -8) {
                ForEach(captures.suffix(3)) { capture in
                    NavigationLink { EvidenceDetailView(capture: capture) } label: {
                        CaptureThumb(capture: capture, size: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
            Button(action: onCapture) {
                Image(systemName: "camera.fill")
                    .font(.subheadline)
                    .frame(width: 36, height: 36)
                    .background(BC.Color.brandSoft, in: Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(BC.Color.brand)
            .accessibilityLabel(Text(verbatim: L("capture.photo")))
        }
        .padding(.vertical, 3)
    }
}

struct CaptureThumb: View {
    let capture: Capture
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            if let image = Thumbnails.image(for: capture, maxPixel: size * 3) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                BC.Color.bgGrouped
            }
            if capture.kind == .video {
                Image(systemName: "play.fill").font(.caption2).foregroundStyle(.white).shadow(radius: 2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BC.Color.bgSecondary, lineWidth: 2))
    }
}
