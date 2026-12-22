import SwiftData
import SwiftUI

struct NewStaySheet: View {
    var onCreated: ((Stay) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SubscriptionStore
    @Query private var stays: [Stay]
    @State private var showingPaywall = false
    @AppStorage(RoomTemplateSettings.storageKey) private var templateRaw = RoomTemplateSettings.defaultRaw
    @AppStorage(ReminderScheduler.storageKey) private var remindersEnabled = false

    struct CustomAreaDraft: Identifiable, Hashable {
        let id = UUID()
        var name: String
        var category: RoomCategory
        var symbol: String
    }

    @State private var scope: CaptureScope = .wholeProperty
    @State private var areaCategory: RoomCategory = .core
    @State private var name = ""
    @State private var guestLabel = ""
    @State private var type: StayType = .rental
    @State private var role: StayRole = .guest
    @State private var checkIn = Calendar.current.startOfDay(for: .now)
    @State private var checkOut = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: .now)) ?? .now

    // Whole Property multi-selection + custom areas
    @State private var selectedRooms: Set<RoomTemplate> = []
    @State private var customAreas: [CustomAreaDraft] = []
    @State private var newCustomName = ""
    @State private var newCustomSymbol = CustomAreaIcons.all[0]

    // Specific Area single focus target
    @State private var focusedTemplate: RoomTemplate? = .bedroom
    @State private var useCustomFocusedArea = false
    @State private var focusedCustomName = ""
    @State private var focusedCustomSymbol = CustomAreaIcons.all[1]

    private var canCreate: Bool {
        let hasName = !name.trimmingCharacters(in: .whitespaces).isEmpty
        guard hasName else { return false }
        switch scope {
        case .wholeProperty, .freeform:
            // Rooms are a help, not a requirement. A stay without any is simply free-form.
            return true
        case .specificArea:
            if useCustomFocusedArea {
                return !focusedCustomName.trimmingCharacters(in: .whitespaces).isEmpty
            }
            return focusedTemplate != nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("scope.title")) {
                    VStack(spacing: BC.Space.xs) {
                        ForEach(CaptureScope.allCases) { option in
                            scopeCard(option)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextField(
                        scope == .specificArea ? L("stay.field.name.area") : L("stay.field.property"),
                        text: $name
                    )
                    .textInputAutocapitalization(.words)

                    TextField(L("stay.field.guest"), text: $guestLabel)
                        .textInputAutocapitalization(.words)

                    Picker(L("stay.field.type"), selection: $type) {
                        ForEach(StayType.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    Picker(L("stay.field.role"), selection: $role) {
                        ForEach(StayRole.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section {
                    DatePicker(L("checklist.checkin"), selection: $checkIn, displayedComponents: .date)
                    DatePicker(L("checklist.checkout"), selection: $checkOut, in: checkIn..., displayedComponents: .date)
                    Toggle(isOn: $remindersEnabled) {
                        Label(L("settings.reminders"), systemImage: "bell.badge")
                    }
                    .onChange(of: remindersEnabled) { _, _ in Haptics.selection() }
                }

                if scope == .wholeProperty {
                    Section {
                        Button {
                            Haptics.success()
                            withAnimation(BC.Motion.snappySpring) {
                                selectedRooms = Set(RoomTemplate.quickTurnover)
                                customAreas = []
                            }
                        } label: {
                            Label(L("stay.quickTurnover"), systemImage: "bolt.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    } footer: {
                        Text(verbatim: L("stay.quickTurnover.footer"))
                    }
                }

                if scope != .freeform {
                Section {
                    Picker(L("roomcat.picker"), selection: $areaCategory) {
                        ForEach(RoomCategory.allCases) { cat in
                            Text(verbatim: cat.title).tag(cat)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .onChange(of: areaCategory) { _, _ in Haptics.selection() }

                    if scope == .specificArea {
                        specificAreaPicker
                    } else {
                        wholePropertyPicker
                    }
                } header: {
                    Text(verbatim: scope == .specificArea ? L("scope.area.choose") : L("settings.roomTemplates"))
                } footer: {
                    if scope == .specificArea {
                        Text(verbatim: L("scope.area.footer"))
                    } else {
                        Text(verbatim: L("scope.whole.footer"))
                    }
                }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(action: create) {
                    Label(scope == .wholeProperty ? L("action.create") : L("action.startCamera"),
                          systemImage: scope == .wholeProperty ? "checkmark" : "camera.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canCreate)
                .padding(.horizontal, BC.Space.md)
                .padding(.vertical, BC.Space.xs)
            }
            .navigationTitle(L("stays.new"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("action.cancel")) { dismiss() } }
            }
            .onAppear { selectedRooms = RoomTemplateSettings.decode(templateRaw) }
            .onChange(of: checkIn) { _, newValue in
                if checkOut < newValue { checkOut = newValue }
            }
        }
        .presentationDetents([.large])
        .sheet(isPresented: $showingPaywall) { PaywallView(reachedLimit: store.plan != nil).environmentObject(store) }
    }

    private func scopeCard(_ option: CaptureScope) -> some View {
        let active = scope == option
        return Button {
            Haptics.selection()
            withAnimation(BC.Motion.snappySpring) {
                scope = option
            }
        } label: {
            HStack(spacing: BC.Space.sm) {
                    Image(systemName: option.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(active ? .white : BC.Color.brand)
                        .frame(width: 34, height: 34)
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BC.Color.brandGradient)
                            } else {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BC.Color.brandSoft)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: option.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(BC.Color.labelPrimary)
                        Text(verbatim: option.subtitle)
                            .font(.caption)
                            .foregroundStyle(BC.Color.labelSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(active ? BC.Color.brand : BC.Color.labelTertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard(radius: BC.Radius.md)
            .overlay(
                RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                    .stroke(active ? BC.Color.brand : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Whole Property Checklist Picker

    @ViewBuilder
    private var wholePropertyPicker: some View {
        let templates = areaCategory == .core ? RoomTemplate.coreTemplates : RoomTemplate.otherTemplates
        ForEach(templates) { room in
            Toggle(isOn: Binding(
                get: { selectedRooms.contains(room) },
                set: { on in
                    Haptics.selection()
                    if on { selectedRooms.insert(room) } else { selectedRooms.remove(room) }
                }
            )) {
                Label(room.localizedTitle, systemImage: room.symbol)
            }
        }

        let categoryCustoms = customAreas.filter { $0.category == areaCategory }
        ForEach(categoryCustoms) { custom in
            HStack {
                Label(custom.name, systemImage: custom.symbol)
                    .foregroundStyle(BC.Color.labelPrimary)
                Spacer()
                Button(role: .destructive) {
                    Haptics.selection()
                    customAreas.removeAll { $0.id == custom.id }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(BC.Color.danger)
                }
                .buttonStyle(.plain)
            }
        }

        customAreaAdderRow { customName, symbol in
            customAreas.append(CustomAreaDraft(name: customName, category: areaCategory, symbol: symbol))
        }
    }

    // MARK: - Specific Area Focused Picker

    @ViewBuilder
    private var specificAreaPicker: some View {
        let templates = areaCategory == .core ? RoomTemplate.coreTemplates : RoomTemplate.otherTemplates
        ForEach(templates) { room in
            let isPicked = !useCustomFocusedArea && focusedTemplate == room
            Button {
                Haptics.selection()
                useCustomFocusedArea = false
                focusedTemplate = room
            } label: {
                HStack {
                    Label(room.localizedTitle, systemImage: room.symbol)
                        .foregroundStyle(BC.Color.labelPrimary)
                    Spacer()
                    if isPicked {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(BC.Color.brand)
                    }
                }
            }
        }

        Button {
            Haptics.selection()
            useCustomFocusedArea = true
            focusedTemplate = nil
        } label: {
            HStack {
                Label(L("area.custom"), systemImage: focusedCustomSymbol)
                    .foregroundStyle(BC.Color.brand)
                Spacer()
                if useCustomFocusedArea {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(BC.Color.brand)
                }
            }
        }

        if useCustomFocusedArea {
            TextField(L("area.name.placeholder"), text: $focusedCustomName)
                .textInputAutocapitalization(.words)
            iconStrip(selection: $focusedCustomSymbol)
        }
    }

    private func customAreaAdderRow(onAdd: @escaping (String, String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: BC.Space.xs) {
            HStack {
                TextField(L("area.custom.name"), text: $newCustomName)
                    .textInputAutocapitalization(.words)
                Button {
                    let trimmed = newCustomName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    Haptics.tap()
                    onAdd(trimmed, newCustomSymbol)
                    newCustomName = ""
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(newCustomName.trimmingCharacters(in: .whitespaces).isEmpty ? BC.Color.labelTertiary : BC.Color.brand)
                }
                .buttonStyle(.plain)
                .disabled(newCustomName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            iconStrip(selection: $newCustomSymbol)
        }
        .padding(.vertical, 4)
    }

    private func iconStrip(selection: Binding<String>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CustomAreaIcons.all, id: \.self) { symbol in
                    let active = selection.wrappedValue == symbol
                    Button {
                        Haptics.selection()
                        selection.wrappedValue = symbol
                    } label: {
                        Image(systemName: symbol)
                            .font(.subheadline)
                            .foregroundStyle(active ? .white : BC.Color.labelSecondary)
                            .frame(width: 44, height: 44)
                            .background(active ? BC.Color.brand : BC.Color.bgGrouped, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Create

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard PlanRules.canAddStay(named: trimmed, activePlaces: PlanRules.activePlaces(in: stays), plan: store.plan) else {
            showingPaywall = true
            return
        }

        let stay = Stay(name: trimmed, type: type, role: role, scope: scope, checkIn: checkIn, checkOut: checkOut,
                        guestLabel: guestLabel.trimmingCharacters(in: .whitespacesAndNewlines))
        modelContext.insert(stay)

        var order = 0
        switch scope {
        case .wholeProperty:
            for template in RoomTemplate.allCases.filter(selectedRooms.contains) {
                let room = Room(template: template, order: order)
                modelContext.insert(room)
                room.stay = stay
                order += 1
            }
            for custom in customAreas {
                let room = Room(customName: custom.name, category: custom.category, symbol: custom.symbol, order: order)
                modelContext.insert(room)
                room.stay = stay
                order += 1
            }
        case .freeform:
            break
        case .specificArea:
            if useCustomFocusedArea {
                let custom = focusedCustomName.trimmingCharacters(in: .whitespacesAndNewlines)
                let room = Room(customName: custom, category: areaCategory, symbol: focusedCustomSymbol, order: 0)
                modelContext.insert(room)
                room.stay = stay
            } else if let template = focusedTemplate {
                let room = Room(template: template, order: 0)
                modelContext.insert(room)
                room.stay = stay
            }
        }

        try? modelContext.save()
        Haptics.success()
        Task { await ReminderScheduler.schedule(for: stay) }
        onCreated?(stay)
        dismiss()
    }
}

/// Which rooms a new stay starts with (Settings › Room templates).
enum RoomTemplateSettings {
    static let storageKey = "roomTemplates"
    static let defaultRaw = RoomTemplate.coreDefaults.map(\.rawValue).joined(separator: ",")

    static func decode(_ raw: String) -> Set<RoomTemplate> {
        Set(raw.split(separator: ",").compactMap { RoomTemplate(rawValue: String($0)) })
    }

    static func encode(_ set: Set<RoomTemplate>) -> String {
        RoomTemplate.allCases.filter(set.contains).map(\.rawValue).joined(separator: ",")
    }
}
