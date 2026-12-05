import PhotosUI
import SwiftData
import SwiftUI

struct StayDetailView: View {
    @Bindable var stay: Stay
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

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
                Picker("checklist.checkin", selection: $phase) {
                    Text("checklist.checkin").tag(Phase.checkIn)
                    Text("checklist.checkout").tag(Phase.checkOut)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                ProgressView(value: Double(stay.capturedRoomCount(for: phase)), total: Double(max(stay.rooms.count, 1))) {
                    Text(progressText(captured: stay.capturedRoomCount(for: phase), total: stay.rooms.count))
                        .font(.subheadline.weight(.semibold))
                }
                .tint(phase.tint)
            }

            Section {
                ForEach(stay.orderedRooms) { room in
                    RoomRow(stay: stay, room: room, phase: phase) {
                        captureTarget = CaptureTarget(phase: phase, room: room)
                    }
                    .contextMenu {
                        Button {
                            importRoom = room
                            showingImport = true
                        } label: { Label("action.importPhotos", systemImage: "photo.badge.plus") }
                    }
                }
                .onDelete(perform: deleteRooms)
                Button { showingAddRoom = true } label: { Label("room.add", systemImage: "plus") }
            }

            Section {
                Button { captureTarget = CaptureTarget(phase: .incident, room: stay.orderedRooms.first) } label: {
                    Label("timeline.incident", systemImage: "exclamationmark.triangle")
                }
                .disabled(stay.rooms.isEmpty)
                NavigationLink { CompareView(stay: stay) } label: {
                    Label("compare.title", systemImage: "rectangle.split.2x1")
                }
                NavigationLink { ExportView(stay: stay) } label: {
                    Label("export.title", systemImage: "square.and.arrow.up")
                }
            }

            Section {
                Button(role: .destructive) { confirmDelete = true } label: { Label("stay.delete", systemImage: "trash") }
            }
        }
        .navigationTitle(stay.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                captureTarget = CaptureTarget(phase: phase, room: nextRoom)
            } label: {
                Label(phase == .checkIn ? "checklist.checkin" : "checklist.checkout", systemImage: "camera.fill")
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
        }
        .alert("room.add", isPresented: $showingAddRoom) {
            TextField("stay.field.name", text: $newRoomName)
            Button("action.cancel", role: .cancel) { newRoomName = "" }
            Button("action.add") { addRoom() }
        }
        .confirmationDialog("stay.delete", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("stay.delete", role: .destructive, action: deleteStay)
        } message: {
            Text("stay.delete.message")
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
                .font(.title2)
                .foregroundStyle(BC.Color.brand)
                .frame(width: 48, height: 48)
                .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(stay.name).font(.title3.bold())
                Text("\(L(stay.type.labelKey)) · \(L(stay.role.labelKey))")
                    .font(.subheadline)
                    .foregroundStyle(BC.Color.labelSecondary)
                Text(Formatters.dateRange(stay.checkIn, stay.checkOut))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelTertiary)
            }
            Spacer()
        }
        .padding(.vertical, BC.Space.xs)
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
        dismiss()
    }

    private func importPhotos(_ items: [PhotosPickerItem], room: Room) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let takenAt = ImageMetadata.captureDate(of: data)
            _ = try? CaptureRecorder.importPhoto(data, takenAt: takenAt, stay: stay, room: room, phase: phase, in: modelContext)
        }
        importItems = []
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
                .frame(width: 36, height: 36)
                .foregroundStyle(captures.isEmpty ? BC.Color.labelSecondary : BC.Color.sealed)
                .background(captures.isEmpty ? BC.Color.bgGrouped : BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(room.displayName).font(.body.weight(.medium))
                if captures.isEmpty {
                    Text("room.notCaptured").font(.caption).foregroundStyle(BC.Color.labelTertiary)
                } else if captures.allSatisfy(\.imported) {
                    StatusPill(text: "seal.imported", systemImage: "exclamationmark.triangle", tone: .warning)
                } else {
                    StatusPill(text: "seal.sealed", systemImage: "checkmark.shield", tone: .sealed)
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
                Image(systemName: "camera")
                    .frame(width: 36, height: 36)
                    .background(BC.Color.brandSoft, in: Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(BC.Color.brand)
            .accessibilityLabel(Text("capture.photo"))
        }
        .padding(.vertical, 2)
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
