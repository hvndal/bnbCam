import SwiftData
import SwiftUI

struct NewStaySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SubscriptionStore
    @Query private var stays: [Stay]
    @State private var showingPaywall = false
    @AppStorage(RoomTemplateSettings.storageKey) private var templateRaw = RoomTemplateSettings.defaultRaw

    @State private var name = ""
    @State private var type: StayType = .rental
    @State private var role: StayRole = .guest
    @State private var checkIn = Calendar.current.startOfDay(for: .now)
    @State private var checkOut = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: .now)) ?? .now
    @State private var selectedRooms: Set<RoomTemplate> = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("stay.field.name", text: $name)
                        .textInputAutocapitalization(.words)
                    Picker("stay.field.type", selection: $type) {
                        ForEach(StayType.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("stay.field.role", selection: $role) {
                        ForEach(StayRole.allCases) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    DatePicker("checklist.checkin", selection: $checkIn, displayedComponents: .date)
                    DatePicker("checklist.checkout", selection: $checkOut, in: checkIn..., displayedComponents: .date)
                }
                Section("settings.roomTemplates") {
                    ForEach(RoomTemplate.allCases) { room in
                        Toggle(isOn: Binding(
                            get: { selectedRooms.contains(room) },
                            set: { on in if on { selectedRooms.insert(room) } else { selectedRooms.remove(room) } }
                        )) {
                            Label(LocalizedStringKey(room.key), systemImage: room.symbol)
                        }
                    }
                }
            }
            .navigationTitle("stays.new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("action.create", action: create)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || selectedRooms.isEmpty)
                }
            }
            .onAppear { selectedRooms = RoomTemplateSettings.decode(templateRaw) }
            .onChange(of: checkIn) { _, newValue in
                // Keep check-out on or after check-in when the first date is moved later.
                if checkOut < newValue { checkOut = newValue }
            }
        }
        .presentationDetents([.large])
        .sheet(isPresented: $showingPaywall) { PaywallView(reachedLimit: store.plan != nil).environmentObject(store) }
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard PlanRules.canAddStay(named: trimmed, activePlaces: PlanRules.activePlaces(in: stays), plan: store.plan) else {
            showingPaywall = true
            return
        }
        let stay = Stay(name: name.trimmingCharacters(in: .whitespaces), type: type, role: role, checkIn: checkIn, checkOut: checkOut)
        modelContext.insert(stay)
        for (index, template) in RoomTemplate.allCases.filter(selectedRooms.contains).enumerated() {
            let room = Room(template: template, order: index)
            modelContext.insert(room)
            room.stay = stay
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}

/// Which rooms a new stay starts with (Settings › Room templates).
enum RoomTemplateSettings {
    static let storageKey = "roomTemplates"
    static let defaultRaw = RoomTemplate.allCases.map(\.rawValue).joined(separator: ",")

    static func decode(_ raw: String) -> Set<RoomTemplate> {
        Set(raw.split(separator: ",").compactMap { RoomTemplate(rawValue: String($0)) })
    }

    static func encode(_ set: Set<RoomTemplate>) -> String {
        RoomTemplate.allCases.filter(set.contains).map(\.rawValue).joined(separator: ",")
    }
}
