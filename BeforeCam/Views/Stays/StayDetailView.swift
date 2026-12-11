import PhotosUI
import SwiftData
import SwiftUI

struct StayDetailView: View {
    @Bindable var stay: Stay
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SubscriptionStore

    @State private var phase: Phase = .checkIn
    @State private var captureTarget: CaptureTarget?
    @State private var showingAddRoom = false
    @State private var newRoomName = ""
    @State private var confirmDelete = false
    @State private var importRoom: Room?
    @State private var importItems: [PhotosPickerItem] = []
    @State private var showingImport = false

    struct CaptureTarget: Identifiable {
        let id = UUID()
        let phase: Phase
        let room: Room?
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

            Section {
                ForEach(stay.orderedRooms) { room in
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
                .onDelete(perform: deleteRooms)
                Button {
                    Haptics.selection()
                    showingAddRoom = true
                } label: {
                    Label(L("room.add"), systemImage: "plus")
                }
            }

            Section {
                Button {
                    Haptics.tap()
                    captureTarget = CaptureTarget(phase: .incident, room: stay.orderedRooms.first)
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
        }
        .fullScreenCover(item: $captureTarget) { target in
            CaptureView(stay: stay, phase: target.phase, startRoom: target.room)
                .environmentObject(store)
        }
        .alert(L("room.add"), isPresented: $showingAddRoom) {
            TextField(L("stay.field.name"), text: $newRoomName)
            Button(L("action.cancel"), role: .cancel) { newRoomName = "" }
            Button(L("action.add")) { addRoom() }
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
            Image(systemName: stay.type.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(BC.Color.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stay.name).font(.title3.bold())
                Text(verbatim: "\(L(stay.type.labelKey)) · \(L(stay.role.labelKey))")
                    .font(.subheadline)
                    .foregroundStyle(BC.Color.labelSecondary)
                Text(verbatim: Formatters.dateRange(stay.checkIn, stay.checkOut))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelTertiary)
            }
            Spacer()
        }
        .padding(.vertical, BC.Space.xs)
    }

    /// Circular progress ring card inspired by Figma 05 Check-in checklist.
    private var progressCard: some View {
        let captured = stay.capturedRoomCount(for: phase)
        let total = max(stay.rooms.count, 1)
        let fraction = Double(captured) / Double(total)
        return HStack(spacing: BC.Space.md) {
            ZStack {
                Circle()
                    .stroke(BC.Color.bgGrouped, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(phase.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(BC.Motion.gentleSpring, value: fraction)
                Text(verbatim: "\(captured)/\(stay.rooms.count)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(BC.Color.labelPrimary)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: progressText(captured: captured, total: stay.rooms.count))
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

    private var nextRoom: Room? {
        stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty } ?? stay.orderedRooms.first
    }

    private func addRoom() {
        let trimmed = newRoomName.trimmingCharacters(in: .whitespaces)
        newRoomName = ""
        guard !trimmed.isEmpty else { return }
        let room = Room(customName: trimmed, order: (stay.rooms.map(\.order).max() ?? -1) + 1)
        modelContext.insert(room)
        room.stay = stay
        try? modelContext.save()
        Haptics.success()
    }

    private func deleteRooms(at offsets: IndexSet) {
        let rooms = stay.orderedRooms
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
