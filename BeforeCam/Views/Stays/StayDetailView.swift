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
    @State private var chainBanner: (valid: Bool, message: String)?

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

    private var continueRoom: Room? {
        visibleRooms.first { stay.captures(in: $0, phase: phase).isEmpty }
            ?? stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty }
    }

    private var bottomCTATitle: String {
        if let target = continueRoom {
            return "Continue: \(target.displayName)"
        }
        return phase == .checkIn ? L("checklist.checkin") : L("checklist.checkout")
    }

    var body: some View {
        List {
            Section {
                header
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if let chainBanner {
                Section {
                    HStack(spacing: BC.Space.sm) {
                        Image(systemName: chainBanner.valid ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(chainBanner.valid ? BC.Color.sealed : BC.Color.danger)
                        Text(verbatim: chainBanner.message)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(BC.Color.labelPrimary)
                        Spacer()
                        Button {
                            withAnimation { self.chainBanner = nil }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(BC.Color.labelTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(chainBanner.valid ? BC.Color.sealedSoft : BC.Color.dangerSoft)
                }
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
                        RoomRow(
                            stay: stay,
                            room: room,
                            phase: phase,
                            onCapture: {
                                Haptics.tap()
                                captureTarget = CaptureTarget(phase: phase, room: room)
                            }
                        )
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
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink { CompareView(stay: stay) } label: {
                    Image(systemName: "rectangle.split.2x1")
                }
                .accessibilityLabel(Text(verbatim: L("compare.title")))

                NavigationLink { ExportView(stay: stay) } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(Text(verbatim: L("export.title")))
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: BC.Space.sm) {
                Button {
                    Haptics.tap()
                    captureTarget = CaptureTarget(phase: phase, room: nextRoom)
                } label: {
                    Label(bottomCTATitle, systemImage: "camera.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(stay.rooms.isEmpty)

                Button {
                    verifyFullChain()
                } label: {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(BC.Color.sealed)
                        .frame(width: 54, height: 54)
                        .background(BC.Color.sealedSoft, in: Circle())
                        .overlay(Circle().stroke(BC.Color.sealed.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(stay.chain.isEmpty)
                .opacity(stay.chain.isEmpty ? 0.45 : 1)
                .accessibilityLabel(Text(verbatim: L("seal.verify")))
            }
            .padding(.horizontal, BC.Space.md)
            .padding(.bottom, BC.Space.xs)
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
        VStack(alignment: .leading, spacing: BC.Space.sm) {
            if let first = stay.captures.filter({ $0.kind == .photo }).min(by: { $0.capturedAt < $1.capturedAt }),
               let cover = Thumbnails.image(for: first, maxPixel: 800) {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 148)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
            }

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
                Text(verbatim: areaCategory == .core
                     ? "Tip: switch to Other Areas for keys, meters & patio."
                     : "Capture keys, utility meters, garage, or custom spots.")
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

    private func verifyFullChain() {
        let result = Sealer.verifyChain(of: stay)
        let valid = (result == .valid)
        if valid {
            Haptics.sealConfirmed()
        } else {
            Haptics.error()
        }
        withAnimation(BC.Motion.snappySpring) {
            chainBanner = (
                valid,
                valid
                    ? "\(L("seal.verified")) · \(stay.chain.count) sealed item\(stay.chain.count == 1 ? "" : "s")"
                    : L("seal.broken")
            )
        }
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

    private var summaryLine: String {
        let captures = stay.captures(in: room, phase: phase)
        let photos = captures.filter { $0.kind == .photo }.count
        let videos = captures.filter { $0.kind == .video }.count
        var parts: [String] = []
        if photos > 0 { parts.append("\(photos) photo\(photos == 1 ? "" : "s")") }
        if videos > 0 { parts.append("\(videos) video\(videos == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let captures = stay.captures(in: room, phase: phase)
        HStack(spacing: BC.Space.sm) {
            if captures.isEmpty {
                Button(action: onCapture) {
                    rowContent(captures: captures)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink {
                    RoomGalleryView(stay: stay, room: room, initialPhase: phase)
                } label: {
                    rowContent(captures: captures)
                }
            }

            Button(action: onCapture) {
                Image(systemName: captures.isEmpty ? "camera.fill" : "plus.viewfinder")
                    .font(.subheadline)
                    .frame(width: 36, height: 36)
                    .background(BC.Color.brandSoft, in: Circle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(BC.Color.brand)
            .accessibilityLabel(Text(verbatim: L("capture.photo")))
        }
        .padding(.vertical, 3)
    }

    private func rowContent(captures: [Capture]) -> some View {
        HStack(spacing: BC.Space.sm) {
            Image(systemName: room.symbol)
                .frame(width: 38, height: 38)
                .foregroundStyle(captures.isEmpty ? BC.Color.labelSecondary : BC.Color.sealed)
                .background(captures.isEmpty ? BC.Color.bgGrouped : BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(verbatim: room.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(BC.Color.labelPrimary)
                    if !captures.isEmpty {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(captures.allSatisfy(\.imported) ? BC.Color.warning : BC.Color.sealed)
                    }
                }
                if captures.isEmpty {
                    Text(verbatim: L("room.notCaptured"))
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelTertiary)
                } else {
                    Text(verbatim: summaryLine)
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
            }

            Spacer(minLength: 4)

            if !captures.isEmpty {
                HStack(spacing: -8) {
                    ForEach(captures.suffix(2)) { capture in
                        CaptureThumb(capture: capture, size: 34)
                    }
                }
            }
        }
    }
}

/// 2-column thumbnail grid showing every capture inside a specific room/area so users can inspect, verify, or add shots.
struct RoomGalleryView: View {
    let stay: Stay
    let room: Room
    let initialPhase: Phase

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SubscriptionStore
    @State private var selectedPhase: Phase?
    @State private var showingCamera = false
    @State private var importItems: [PhotosPickerItem] = []
    @State private var showingImport = false

    private var captures: [Capture] {
        stay.captures
            .filter { $0.room?.id == room.id && (selectedPhase == nil || $0.phase == selectedPhase) }
            .sorted { $0.capturedAt > $1.capturedAt }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: BC.Space.md) {
                Picker("Phase", selection: $selectedPhase) {
                    Text(verbatim: "All").tag(Phase?.none)
                    Text(verbatim: L("checklist.checkin")).tag(Phase?.some(.checkIn))
                    Text(verbatim: L("checklist.checkout")).tag(Phase?.some(.checkOut))
                    Text(verbatim: L("timeline.incident")).tag(Phase?.some(.incident))
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, BC.Space.md)
                .padding(.top, BC.Space.xs)
                .onChange(of: selectedPhase) { _, _ in Haptics.selection() }

                if captures.isEmpty {
                    ContentUnavailableView {
                        Label(room.displayName, systemImage: room.symbol)
                    } description: {
                        Text(verbatim: L("room.notCaptured"))
                    } actions: {
                        Button(L("capture.photo")) {
                            Haptics.tap()
                            showingCamera = true
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                    .padding(.top, BC.Space.xl)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(captures) { capture in
                            NavigationLink {
                                EvidenceDetailView(capture: capture)
                            } label: {
                                galleryTile(capture)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, BC.Space.md)
                }
            }
            .padding(.bottom, 100)
        }
        .background(BC.Color.bgPrimary)
        .navigationTitle(room.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showingImport = true
                } label: {
                    Image(systemName: "photo.badge.plus")
                }
                Button {
                    Haptics.tap()
                    showingCamera = true
                } label: {
                    Image(systemName: "camera.fill")
                }
            }
        }
        .onAppear {
            if selectedPhase == nil {
                selectedPhase = initialPhase
            }
        }
        .fullScreenCover(isPresented: $showingCamera) {
            CaptureView(stay: stay, phase: selectedPhase ?? initialPhase, startRoom: room)
                .environmentObject(store)
        }
        .photosPicker(isPresented: $showingImport, selection: $importItems, maxSelectionCount: 20, matching: .images)
        .onChange(of: importItems) { _, items in
            guard !items.isEmpty else { return }
            let targetPhase = selectedPhase ?? initialPhase
            Task {
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                    let takenAt = ImageMetadata.captureDate(of: data)
                    _ = try? CaptureRecorder.importPhoto(data, takenAt: takenAt, stay: stay, room: room, phase: targetPhase, in: modelContext)
                }
                importItems = []
                Haptics.success()
            }
        }
    }

    private func galleryTile(_ capture: Capture) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .frame(height: 170)
                .overlay {
                    if let image = Thumbnails.image(for: capture, maxPixel: 500) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        BC.Color.bgGrouped
                    }
                }
                .clipped()

            HStack {
                StatusPill(
                    verbatim: "#\(capture.sequence)",
                    systemImage: capture.imported ? "photo.badge.plus" : "checkmark.shield.fill",
                    tone: capture.imported ? .warning : .sealed
                )
                Spacer()
                if capture.newDamage {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(BC.Color.danger, in: Circle())
                } else if capture.kind == .video {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(.black.opacity(0.55), in: Circle())
                }
            }
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                .stroke(BC.Color.separator.opacity(0.45), lineWidth: 0.5)
        )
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
