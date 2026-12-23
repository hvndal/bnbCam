import SwiftData
import SwiftUI

/// Interactive Check-In vs. Check-Out comparison with a draggable split-curtain slider,
/// pinch-to-zoom, haptic center detent, non-destructive damage flagging, and side-by-side grid.
struct CompareView: View {
    enum ViewMode: String, CaseIterable, Identifiable {
        case slider, sideBySide
        var id: String { rawValue }
    }

    let stay: Stay
    @Environment(\.modelContext) private var modelContext
    @State private var mode: ViewMode = .slider
    @State private var onlyDamage = false
    @State private var selectedRoomID: UUID?
    @State private var beforeIndex = 0
    @State private var afterIndex = 0

    /// A room, or the pictures taken without one.
    struct Space: Identifiable {
        let id: UUID
        let room: Room?
        var displayName: String { room?.displayName ?? L("capture.free") }
        var symbol: String { room?.symbol ?? "camera.viewfinder" }
    }

    private func captures(in space: Space, phase: Phase) -> [Capture] {
        guard let room = space.room else { return stay.unfiledCaptures(phase: phase) }
        return stay.captures(in: room, phase: phase)
    }

    private var roomsToDisplay: [Space] {
        // Skipped rooms have nothing to compare unless something was taken there after all.
        var base = stay.orderedRooms
            .filter { room in !room.skipped || stay.captures.contains { $0.room?.id == room.id } }
            .map { Space(id: $0.id, room: $0) }
        if !stay.unfiledCaptures().isEmpty { base.append(Space(id: stay.id, room: nil)) }
        guard onlyDamage else { return base }
        return base.filter { room in
            let afters = captures(in: room, phase: .checkOut) + captures(in: room, phase: .incident)
            return afters.contains(where: \.newDamage)
        }
    }

    private var selectedRoom: Space? {
        if let id = selectedRoomID, let match = roomsToDisplay.first(where: { $0.id == id }) {
            return match
        }
        // Prefer first room that has both Before & After photos for immediate comparison
        return roomsToDisplay.first(where: {
            !captures(in: $0, phase: .checkIn).filter({ $0.kind == .photo }).isEmpty
            && !(captures(in: $0, phase: .checkOut) + captures(in: $0, phase: .incident)).filter({ $0.kind == .photo }).isEmpty
        }) ?? roomsToDisplay.first
    }

    var body: some View {
        VStack(spacing: 0) {
            controlsBar

            if roomsToDisplay.isEmpty {
                ContentUnavailableView {
                    Label(L("compare.title"), systemImage: "rectangle.split.2x1")
                } description: {
                    Text(verbatim: onlyDamage ? L("compare.noDamage") : L("timeline.empty.body"))
                }
            } else if mode == .slider, let room = selectedRoom {
                sliderComparison(for: room)
            } else {
                sideBySideList
            }
        }
        .brandCanvas()
        .navigationTitle(L("compare.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Top Controls

    private var controlsBar: some View {
        VStack(spacing: BC.Space.xs) {
            HStack(spacing: BC.Space.sm) {
                Picker(L("compare.mode"), selection: $mode) {
                    Text(verbatim: L("compare.mode.slider")).tag(ViewMode.slider)
                    Text(verbatim: L("compare.mode.side")).tag(ViewMode.sideBySide)
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in Haptics.selection() }

                Toggle(isOn: $onlyDamage) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(onlyDamage ? BC.Color.danger : BC.Color.labelSecondary)
                }
                .toggleStyle(.button)
                .tint(BC.Color.dangerSoft)
                .onChange(of: onlyDamage) { _, _ in Haptics.selection() }
                .accessibilityLabel(Text(verbatim: L("compare.onlyDamage")))
            }

            if mode == .slider && !roomsToDisplay.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(roomsToDisplay) { room in
                            let active = selectedRoom?.id == room.id
                            let hasDamage = (captures(in: room, phase: .checkOut) + captures(in: room, phase: .incident)).contains(where: \.newDamage)
                            Button {
                                Haptics.selection()
                                withAnimation(BC.Motion.snappySpring) {
                                    selectedRoomID = room.id
                                    beforeIndex = 0
                                    afterIndex = 0
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: room.symbol)
                                        .font(.caption)
                                    Text(verbatim: room.displayName)
                                        .font(.caption.weight(.semibold))
                                    if hasDamage {
                                        Circle().fill(BC.Color.danger).frame(width: 6, height: 6)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .foregroundStyle(active ? .white : BC.Color.labelPrimary)
                                .background(active ? BC.Color.brandGradient : LinearGradient(colors: [BC.Color.bgSecondary, BC.Color.bgSecondary], startPoint: .top, endPoint: .bottom), in: Capsule())
                                .overlay(Capsule().stroke(active ? Color.clear : BC.Color.separator, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, BC.Space.md)
        .padding(.vertical, BC.Space.xs)
    }

    // MARK: - Interactive Split-Curtain Slider Mode

    private func sliderComparison(for room: Space) -> some View {
        let befores = captures(in: room, phase: .checkIn).filter { $0.kind == .photo }
        let afterPool = captures(in: room, phase: .checkOut) + captures(in: room, phase: .incident)
        let afters = (onlyDamage ? afterPool.filter(\.newDamage) : afterPool).filter { $0.kind == .photo }

        let safeBefore = befores.isEmpty ? nil : befores[min(beforeIndex, befores.count - 1)]
        let safeAfter = afters.isEmpty ? nil : afters[min(afterIndex, afters.count - 1)]

        return ScrollView {
            VStack(spacing: BC.Space.md) {
                BeforeAfterCurtain(before: safeBefore, after: safeAfter)

                // Photo selectors if a room has multiple Before or After captures
                if befores.count > 1 || afters.count > 1 {
                    HStack(spacing: BC.Space.sm) {
                        if befores.count > 1 {
                            indexStepper(
                                title: L("checklist.checkin"),
                                count: befores.count,
                                index: $beforeIndex,
                                tint: BC.Color.sealed
                            )
                        }
                        if afters.count > 1 {
                            indexStepper(
                                title: L("checklist.checkout"),
                                count: afters.count,
                                index: $afterIndex,
                                tint: BC.Color.brand
                            )
                        }
                    }
                }

                if let targetCapture = safeAfter ?? safeBefore {
                    DamageCalloutCard(capture: targetCapture) {
                        try? modelContext.save()
                    }
                }
            }
            .padding(BC.Space.md)
            .padding(.bottom, 96)
        }
    }

    private func indexStepper(title: String, count: Int, index: Binding<Int>, tint: Color) -> some View {
        let safe = min(index.wrappedValue, max(0, count - 1))
        return HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text(verbatim: title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Spacer()
            Button {
                Haptics.selection()
                index.wrappedValue = (safe - 1 + count) % count
            } label: {
                Image(systemName: "chevron.backward").font(.caption.weight(.bold)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            Text(verbatim: "\(safe + 1)/\(count)")
                .font(.caption.weight(.bold).monospacedDigit())
            Button {
                Haptics.selection()
                index.wrappedValue = (safe + 1) % count
            } label: {
                Image(systemName: "chevron.forward").font(.caption.weight(.bold)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(BC.Color.brand)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity)
        .surfaceCard(radius: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: "\(safe + 1)/\(count)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: index.wrappedValue = (safe + 1) % count
            case .decrement: index.wrappedValue = (safe - 1 + count) % count
            @unknown default: break
            }
        }
    }

    // MARK: - Classic Side-by-Side Grid Mode

    private var sideBySideList: some View {
        List {
            ForEach(roomsToDisplay) { room in
                let before = captures(in: room, phase: .checkIn)
                let after = filtered(captures(in: room, phase: .checkOut) + captures(in: room, phase: .incident))
                Section {
                    CompareRow(before: onlyDamage ? [] : before, after: after)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                } header: {
                    Label { Text(verbatim: room.displayName) } icon: { Image(systemName: room.symbol) }
                }
            }
        }
    }

    private func filtered(_ captures: [Capture]) -> [Capture] {
        onlyDamage ? captures.filter(\.newDamage) : captures
    }
}

// MARK: - Split Curtain Canvas with Pinch-to-Zoom & Haptic Center Detent

private struct BeforeAfterCurtain: View {
    let before: Capture?
    let after: Capture?

    @State private var splitFraction: CGFloat = 0.50
    @State private var crossedCenter = false
    @State private var zoom: CGFloat = 1.0
    @State private var gestureZoom: CGFloat = 1.0
    @State private var beforeImage: UIImage?
    @State private var afterImage: UIImage?

    private var effectiveZoom: CGFloat {
        max(1.0, min(3.0, zoom * gestureZoom))
    }

    var body: some View {
        VStack(spacing: BC.Space.xs) {
            GeometryReader { geo in
                let size = geo.size
                let dividerX = size.width * splitFraction

                ZStack {
                    Color.black

                    if let beforeImage, let afterImage {
                        // Layer 1: Check-In (Before)
                        Image(uiImage: beforeImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                            .scaleEffect(effectiveZoom)
                            .clipped()

                        // Layer 2: Check-Out (After) masked from split divider to right edge
                        Image(uiImage: afterImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                            .scaleEffect(effectiveZoom)
                            .clipped()
                            .mask(
                                HStack(spacing: 0) {
                                    Color.clear.frame(width: dividerX)
                                    Color.black
                                }
                            )

                        // Divider line + handle
                        Rectangle()
                            .fill(.white)
                            .frame(width: 2.5, height: size.height)
                            .shadow(color: .black.opacity(0.45), radius: 4)
                            .position(x: dividerX, y: size.height / 2)

                        ZStack {
                            Circle()
                                .fill(.white)
                                .frame(width: 38, height: 38)
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left")
                                Image(systemName: "chevron.right")
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(BC.Color.brand)
                        }
                        .position(x: dividerX, y: size.height / 2)
                    } else if let solo = beforeImage ?? afterImage {
                        Image(uiImage: solo)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                            .scaleEffect(effectiveZoom)
                            .clipped()
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "rectangle.split.2x1")
                                .font(.largeTitle)
                                .foregroundStyle(.white.opacity(0.45))
                            Text(verbatim: L("compare.empty.hint"))
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, BC.Space.lg)
                        }
                    }

                    // Corner Timestamp Labels
                    VStack {
                        HStack {
                            if let before {
                                phaseBadge(L("checklist.checkin"), date: before.capturedAt, tint: BC.Color.sealed)
                            }
                            Spacer()
                            if let after {
                                phaseBadge(L(after.phase.labelKey), date: after.capturedAt, tint: after.phase.tint)
                            }
                        }
                        Spacer()
                        if effectiveZoom > 1.05 {
                            Text(verbatim: String(format: "%.1f× · ", effectiveZoom) + L("compare.zoomReset"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.55), in: Capsule())
                        }
                    }
                    .padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard beforeImage != nil && afterImage != nil else { return }
                            let next = max(0.05, min(0.95, value.location.x / max(size.width, 1)))
                            let nearCenter = abs(next - 0.5) < 0.018
                            if nearCenter && !crossedCenter {
                                Haptics.selection()
                                crossedCenter = true
                                splitFraction = 0.5
                            } else {
                                if !nearCenter { crossedCenter = false }
                                splitFraction = next
                            }
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { scale in gestureZoom = scale }
                        .onEnded { scale in
                            zoom = max(1.0, min(3.0, zoom * scale))
                            gestureZoom = 1.0
                        }
                )
                .onTapGesture(count: 2) {
                    Haptics.selection()
                    withAnimation(BC.Motion.snappySpring) {
                        zoom = 1.0
                        splitFraction = 0.5
                    }
                }
            }
            .frame(height: 410)
            .accessibilityElement(children: .combine)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: splitFraction = min(0.95, splitFraction + 0.1)
                case .decrement: splitFraction = max(0.05, splitFraction - 0.1)
                @unknown default: break
                }
            }
        }
        .task(id: before?.id) {
            beforeImage = await loadImage(before)
        }
        .task(id: after?.id) {
            afterImage = await loadImage(after)
        }
    }

    private func phaseBadge(_ label: String, date: Date, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(verbatim: label)
                    .font(.caption2.weight(.bold))
            }
            Text(verbatim: Formatters.dateTime.string(from: date))
                .font(.system(size: 10, weight: .medium))
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.black.opacity(0.60), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func loadImage(_ capture: Capture?) async -> UIImage? {
        guard let capture else { return nil }
        let url = capture.fileURL
        return await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil as UIImage? }
            return UIImage(data: data) ?? Thumbnails.image(for: capture, maxPixel: 1200)
        }.value
    }
}

private struct DamageCalloutCard: View {
    @Bindable var capture: Capture
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BC.Space.sm) {
            Toggle(isOn: $capture.newDamage) {
                Label(L("compare.newDamage"), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(capture.newDamage ? BC.Color.danger : BC.Color.labelPrimary)
            }
            .tint(BC.Color.danger)
            .onChange(of: capture.newDamage) { _, isNew in
                if isNew { Haptics.warning() } else { Haptics.selection() }
                onSave()
            }

            TextField(L("evidence.note.placeholder"), text: $capture.note, axis: .vertical)
                .lineLimit(2...4)
                .padding(10)
                .background(BC.Color.bgGrouped, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onChange(of: capture.note) { _, _ in onSave() }

            HStack {
                Text(verbatim: L("evidence.note.footer"))
                    .font(.caption2)
                    .foregroundStyle(BC.Color.labelTertiary)
                Spacer()
                NavigationLink { EvidenceDetailView(capture: capture) } label: {
                    Text(verbatim: L("evidence.details"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BC.Color.brand)
                }
            }
        }
        .padding(BC.Space.md)
        .surfaceCard(radius: BC.Radius.md)
    }
}

// MARK: - Classic Side-by-Side Helpers

private struct CompareRow: View {
    let before: [Capture]
    let after: [Capture]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            column(title: "checklist.checkin", captures: before)
            column(title: "checklist.checkout", captures: after)
        }
    }

    private func column(title: LocalizedStringKey, captures: [Capture]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if captures.isEmpty {
                RoundedRectangle(cornerRadius: BC.Radius.sm)
                    .strokeBorder(BC.Color.separator, style: StrokeStyle(lineWidth: 1, dash: [4]))
                    .frame(height: 110)
                    .overlay { Text("room.notCaptured").font(.caption).foregroundStyle(.secondary) }
            } else {
                ForEach(captures) { capture in
                    NavigationLink { EvidenceDetailView(capture: capture) } label: {
                        CompareTile(capture: capture)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct CompareTile: View {
    let capture: Capture

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .frame(height: 110)
                .overlay {
                    if let image = Thumbnails.image(for: capture, maxPixel: 400) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        BC.Color.bgGrouped
                    }
                }
                .clipped()
            HStack(spacing: 4) {
                if capture.kind == .video { Image(systemName: "play.fill") }
                Text(verbatim: Formatters.dateTime.string(from: capture.capturedAt))
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(4)
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
            .padding(4)
        }
        .clipShape(RoundedRectangle(cornerRadius: BC.Radius.sm, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if capture.newDamage {
                StatusPill(verbatim: L("compare.newDamage"), systemImage: "exclamationmark.triangle.fill", tone: .danger)
                    .padding(4)
            }
        }
    }
}
