import AVFoundation
import AVKit
import SwiftData
import SwiftUI
import UIKit

/// The camera. One rule decides everything here: whatever the shutter takes is kept.
///
/// - Rooms guide, they never block. "Free-form" shoots without a room, and a room this home lacks can be skipped.
/// - With no stay set up, pictures go to "Quick captures", so the camera works from the first second.
/// - Saving happens in `CapturePipeline`, which outlives this screen: closing the camera, a phone call or a crash
///   never loses a picture or a clip.
/// - Controls are Liquid Glass and at least 44 pt; the picture stays clear of anything that is not needed.
struct CaptureView: View {
    private let startRoom: Room?
    /// Opened straight after onboarding for the free "aha" photo: creates the first stay if needed,
    /// and after the photo plays the Locking Proof moment and opens the finished Evidence Card.
    private let firstProof: Bool
    /// Opened from a free-form button: no room is picked, whatever was used last.
    private let startFreeform: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage("burnInLocation") private var burnInLocation = true
    @AppStorage("cameraGridEnabled") private var gridEnabled = false
    /// Remembers the choice between free-form and room by room for cameras opened without a room.
    @AppStorage("cameraFreeform") private var prefersFreeform = false
    @AppStorage(CaptureRecorder.autoSaveKey) private var autoSaveToPhotos = false
    @AppStorage(CaptureRecorder.photosOfferSeenKey) private var photosOfferSeen = false
    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]

    @StateObject private var camera = CameraController()
    @StateObject private var location = LocationProvider()
    @StateObject private var level = MotionLevelProvider()
    @ObservedObject private var pipeline = CapturePipeline.shared

    @Namespace private var modeNamespace
    /// Where pictures go. Nil until the first shot when nothing is set up yet.
    @State private var activeStay: Stay?
    @State private var phase: Phase
    /// Nil means free-form.
    @State private var room: Room?
    @State private var showingTray = false
    @State private var exposing = false
    @State private var lastCapture: Capture?
    @State private var inspectingCapture: Capture?
    @State private var flash = false
    @State private var sealMomentActive = false
    @State private var savedPulse = false
    @State private var errorMessage: String?
    @State private var recordingStart: Date?
    /// A recording was asked for and its file is not closed yet.
    @State private var recordingBusy = false
    @State private var focusPoint: CGPoint?
    @State private var selectedAngleIndex = 0
    @State private var showingPaywall = false
    @State private var lockingProof = false
    @State private var showingPhotosOffer = false

    // Check-out ghost overlay
    @State private var ghostEnabled = true
    @State private var ghostOpacity: Double = 0.30
    @State private var ghostIndex: Int = 0
    @State private var ghostImage: UIImage?

    // One camera session = one walkthrough. Shots are numbered inside it for the session log.
    @State private var sessionID = UUID().uuidString
    @State private var sessionShotCount = 0

    init(stay: Stay?, phase: Phase, startRoom: Room? = nil, freeform: Bool = false, firstProof: Bool = false) {
        self.startRoom = startRoom
        self.firstProof = firstProof
        startFreeform = freeform
        _activeStay = State(initialValue: stay)
        _phase = State(initialValue: phase)
        _room = State(initialValue: startRoom)
    }

    private var cameraReady: Bool { camera.isAuthorized && camera.isAvailable }

    private var shotAngles: [String] { room?.suggestedShots ?? [] }

    private var currentRoomCaptures: Int {
        guard let activeStay, let room else { return 0 }
        return activeStay.captures(in: room, phase: phase).count
    }

    private var checkInReferencePhotos: [Capture] {
        guard phase != .checkIn, let activeStay, let room else { return [] }
        return activeStay.captures(in: room, phase: .checkIn).filter { $0.kind == .photo }
    }

    private var activeGhostCapture: Capture? {
        let refs = checkInReferencePhotos
        guard !refs.isEmpty else { return nil }
        return refs[max(0, min(ghostIndex, refs.count - 1))]
    }

    /// Stays the camera can switch to: anything not over yet, plus the one in use.
    private var destinations: [Stay] {
        stays.filter { ($0.bucket() != .past && !$0.isQuickCapture) || $0.id == activeStay?.id }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            preview

            if cameraReady {
                if gridEnabled { ruleOfThirdsGrid }
                if level.isAvailable && !level.isLevel { horizonLevelIndicator }
            }

            SealMomentOverlay(active: sealMomentActive)

            if flash {
                Color.black
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }

            VStack(spacing: BC.Space.xs) {
                topBar
                if cameraReady { statusStack }
                Spacer(minLength: 0)
                if cameraReady {
                    telemetry
                    if room != nil && !camera.isRecording { shotStrip }
                    zoomAndModeRow
                }
                bottomControls
            }

            if lockingProof {
                LockingProofOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .modifier(HardwareShutter(enabled: cameraReady && inspectingCapture == nil && !showingPaywall, action: shutterTapped))
        .task { await open() }
        .task(id: activeGhostCapture?.id) { await loadGhostOverlayImage() }
        .onChange(of: room?.id) { _, _ in
            ghostIndex = 0
            selectedAngleIndex = min(currentRoomCaptures, max(0, shotAngles.count - 1))
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Close the file ourselves while there is still time, instead of leaving it to the system.
            if newPhase == .background { camera.stopRecording() }
        }
        .onDisappear {
            // Finishes pictures in progress and a running recording before the session ends.
            camera.stop()
            location.stop()
            level.stop()
        }
        .sheet(item: $inspectingCapture) { capture in
            NavigationStack {
                EvidenceDetailView(capture: capture)
                    .environmentObject(store)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(L("action.close")) { inspectingCapture = nil }
                        }
                    }
            }
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView().environmentObject(store)
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(verbatim: errorMessage ?? "")
        }
    }

    private func open() async {
        if firstProof, activeStay == nil, FreeProof.allowsCapture(plan: store.plan) {
            activeStay = FirstProofSetup.makeStay(in: modelContext)
        }
        if room == nil, !startFreeform, let activeStay, firstProof || !prefersFreeform {
            room = activeStay.nextOpenRoom(for: phase)
        }
        Haptics.prepare()
        location.start()
        level.start()
        TimeAuthority.shared.beginSession()
        await camera.start()
    }

    // MARK: - Picture

    @ViewBuilder private var preview: some View {
        if cameraReady {
            ZStack {
                CameraPreview(session: camera.session) { viewPoint, devicePoint in
                    camera.focus(at: devicePoint)
                    Haptics.selection()
                    withAnimation(BC.Motion.snappySpring) {
                        focusPoint = viewPoint
                        showingTray = false
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1100))
                        withAnimation(.easeOut(duration: 0.35)) { focusPoint = nil }
                    }
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)

                if ghostEnabled, let ghostImage {
                    Image(uiImage: ghostImage)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea()
                        .opacity(ghostOpacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if let point = focusPoint {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.yellow, lineWidth: 1.8)
                        .frame(width: 72, height: 72)
                        .position(point)
                        .transition(.scale(scale: 1.35).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
        } else {
            unavailableState
        }
    }

    private var ruleOfThirdsGrid: some View {
        GeometryReader { geo in
            Path { path in
                for i in 1...2 {
                    let x = geo.size.width * CGFloat(i) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    let y = geo.size.height * CGFloat(i) / 3
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.8)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Shows only while the phone is tilted, so a level picture has nothing over it.
    private var horizonLevelIndicator: some View {
        HStack(spacing: 8) {
            Rectangle().fill(.white.opacity(0.55)).frame(width: 10, height: 1.5)
            Capsule()
                .fill(.white.opacity(0.9))
                .frame(width: 40, height: 2.2)
                .rotationEffect(.degrees(-level.rollDegrees))
            Rectangle().fill(.white.opacity(0.55)).frame(width: 10, height: 1.5)
        }
        .shadow(color: .black.opacity(0.4), radius: 3)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var unavailableState: some View {
        VStack(spacing: BC.Space.md) {
            Image(systemName: camera.isAuthorized ? "camera.metering.unknown" : "camera.fill")
                .font(.system(size: 46))
                .foregroundStyle(.white.opacity(0.85))
            Text(verbatim: camera.isAuthorized ? L("capture.unavailable.title") : L("capture.denied.title"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            Text(verbatim: camera.isAuthorized ? L("capture.unavailable.body") : L("capture.denied.body"))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
            if !camera.isAuthorized {
                Button(L("settings.openSystem")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 260)
            }
        }
        .padding(BC.Space.xxl)
    }

    // MARK: - Top: close, where it goes, light

    private var topBar: some View {
        VStack(spacing: BC.Space.xs) {
            GlassGroup {
                HStack(spacing: BC.Space.xs) {
                    CameraRoundButton(symbol: "xmark", label: L("action.close")) {
                        Haptics.selection()
                        dismiss()
                    }
                    Spacer(minLength: 0)
                    destinationPill
                    Spacer(minLength: 0)
                    CameraRoundButton(symbol: camera.flashMode.symbol, label: L("capture.flash"), isOn: camera.flashMode == .on) {
                        Haptics.selection()
                        camera.flashMode = camera.flashMode.next
                    }
                }
            }
            if showingTray {
                tray.transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, BC.Space.md)
        .padding(.top, BC.Space.xs)
    }

    /// Always says where the next picture goes. Tap to change it.
    private var destinationPill: some View {
        Button {
            Haptics.selection()
            withAnimation(BC.Motion.snappySpring) { showingTray.toggle() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: room?.symbol ?? "camera.viewfinder")
                    .font(.footnote.weight(.semibold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: room?.displayName ?? L("capture.free"))
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: "\(activeStay?.name ?? L("quick.stayName")) · \(L(phase.labelKey))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .rotationEffect(.degrees(showingTray ? 180 : 0))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(Capsule())
            .cameraGlass(Capsule(), interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(camera.isRecording || recordingBusy)
        .accessibilityLabel(Text(verbatim: "\(L("capture.savingTo")): \(activeStay?.name ?? L("quick.stayName")), \(room?.displayName ?? L("capture.free"))"))
    }

    private var tray: some View {
        VStack(alignment: .leading, spacing: BC.Space.sm) {
            Picker(L("evidence.phase"), selection: $phase) {
                ForEach(Phase.allCases) { Text(verbatim: L($0.labelKey)).tag($0) }
            }
            .pickerStyle(.segmented)

            Menu {
                ForEach(destinations) { stay in
                    Button {
                        choose(stay)
                    } label: {
                        Label(stay.name, systemImage: stay.id == activeStay?.id ? "checkmark" : stay.type.symbol)
                    }
                }
                Button {
                    choose(nil)
                } label: {
                    Label(L("quick.stayName"), systemImage: "camera.viewfinder")
                }
            } label: {
                HStack {
                    Text(verbatim: L("capture.savingTo")).foregroundStyle(.white.opacity(0.8))
                    Text(verbatim: activeStay?.name ?? L("quick.stayName")).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold))
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BC.Space.xs) {
                        trayChip(title: L("capture.free"), symbol: "camera.viewfinder", selected: room == nil, done: false) {
                            prefersFreeform = true
                            select(nil)
                        }
                        ForEach(activeStay?.orderedRooms ?? []) { item in
                            trayChip(title: item.displayName, symbol: item.symbol, selected: room?.id == item.id,
                                     done: !(activeStay?.captures(in: item, phase: phase).isEmpty ?? true), dimmed: item.skipped) {
                                prefersFreeform = false
                                select(item)
                            }
                            .id(item.id)
                        }
                        if let activeStay { addRoomMenu(for: activeStay) }
                    }
                }
                .onAppear { if let id = room?.id { proxy.scrollTo(id, anchor: .center) } }
            }

            if let room {
                if currentRoomCaptures == 0 {
                    Button {
                        toggleSkip(room)
                    } label: {
                        Label(room.skipped ? L("capture.unskipRoom") : L("capture.skipRoom"),
                              systemImage: room.skipped ? "arrow.uturn.backward" : "forward.end")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text(verbatim: L("capture.free.hint"))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
            }

            Toggle(isOn: $gridEnabled) {
                Label(L("capture.grid"), systemImage: "grid").font(.subheadline)
            }
            .tint(BC.Color.sealed)
            .foregroundStyle(.white)
        }
        .padding(BC.Space.md)
        .cameraGlass(RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous), tint: .black.opacity(0.62))
    }

    private func trayChip(title: String, symbol: String, selected: Bool, done: Bool, dimmed: Bool = false,
                          action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            withAnimation(BC.Motion.snappySpring) { action() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: done ? "checkmark.circle.fill" : symbol)
                Text(verbatim: title).strikethrough(dimmed)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(selected ? Color.black : .white)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(selected ? Color.white : Color.white.opacity(0.16), in: Capsule())
            .opacity(dimmed && !selected ? 0.6 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(Text(verbatim: done ? L("capture.saved") : (dimmed ? L("room.skipped") : "")))
    }

    private func addRoomMenu(for stay: Stay) -> some View {
        let existing = Set(stay.rooms.compactMap(\.templateKey))
        let missing = RoomTemplate.allCases.filter { !existing.contains($0.key) }
        return Menu {
            ForEach(missing) { template in
                Button {
                    addRoom(template, to: stay)
                } label: {
                    Label(template.localizedTitle, systemImage: template.symbol)
                }
            }
        } label: {
            Label(L("room.add"), systemImage: "plus")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Color.white.opacity(0.16), in: Capsule())
        }
    }

    // MARK: - Status: at most one message at a time

    @ViewBuilder private var statusStack: some View {
        VStack(spacing: BC.Space.xs) {
            if let notice = pipeline.notice {
                CaptureNoticeBanner(notice: notice) {
                    pipeline.notice = nil
                    Task { await pipeline.copyOwedToPhotos(in: modelContext, askPermission: true) }
                } onClose: {
                    withAnimation(BC.Motion.snappySpring) { pipeline.notice = nil }
                }
                .environment(\.colorScheme, .light)
            } else if camera.isInterrupted {
                statusPill(L("capture.interrupted"), symbol: "phone.fill")
            } else if let start = recordingStart {
                recordingBadge(since: start)
            } else if showingPhotosOffer {
                photosOffer
            } else if camera.mode == .video && !camera.hasSound {
                statusPill(L("capture.noSound"), symbol: "mic.slash.fill")
            }

            if !checkInReferencePhotos.isEmpty && !showingTray && !camera.isRecording { ghostControls }
        }
        .padding(.horizontal, BC.Space.md)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func statusPill(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .cameraGlass(Capsule())
    }

    private func recordingBadge(since start: Date) -> some View {
        TimelineView(.periodic(from: start, by: 0.5)) { timeline in
            let elapsed = max(0, Int(timeline.date.timeIntervalSince(start)))
            HStack(spacing: 7) {
                Circle().fill(.white).frame(width: 8, height: 8)
                Text(verbatim: String(format: "%02d:%02d", elapsed / 60, elapsed % 60))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                if !camera.hasSound { Image(systemName: "mic.slash.fill").font(.caption) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(uiColor: UIColor(hex: 0xC6211D)), in: Capsule())
        }
    }

    /// Asked once, after the first picture is safe. Nothing is copied to Photos without a yes.
    private var photosOffer: some View {
        VStack(alignment: .leading, spacing: BC.Space.sm) {
            Text(verbatim: L("photos.offer.title")).font(.headline)
            Text(verbatim: L("photos.offer.body"))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: BC.Space.sm) {
                Button(L("photos.offer.yes")) { answerPhotosOffer(true) }
                    .buttonStyle(CompactActionButtonStyle())
                Button(L("paywall.notNow")) { answerPhotosOffer(false) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(BC.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cameraGlass(RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous), tint: .black.opacity(0.62))
    }

    /// The matching check-in photo laid over the picture, with a strip to pick another one.
    private var ghostControls: some View {
        let refs = checkInReferencePhotos
        let selected = max(0, min(ghostIndex, refs.count - 1))
        return HStack(spacing: BC.Space.sm) {
            Button {
                Haptics.selection()
                withAnimation(BC.Motion.snappySpring) { ghostEnabled.toggle() }
            } label: {
                Image(systemName: ghostEnabled ? "eye.fill" : "eye.slash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: L("ghost.label")))
            .accessibilityAddTraits(ghostEnabled ? .isSelected : [])

            if ghostEnabled {
                Slider(value: $ghostOpacity, in: 0.10...0.70)
                    .tint(BC.Color.oat)
                    .frame(minWidth: 70, maxWidth: 110)
                    .accessibilityLabel(Text(verbatim: L("ghost.opacity")))
                if refs.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(refs.enumerated()), id: \.element.id) { index, reference in
                                Button {
                                    Haptics.selection()
                                    ghostIndex = index
                                } label: {
                                    CaptureThumb(capture: reference, size: 44)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(index == selected ? BC.Color.oat : .clear, lineWidth: 2.5)
                                        )
                                        .opacity(index == selected ? 1 : 0.7)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: "\(L("ghost.pick")) \(index + 1)"))
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 56)
        .cameraGlass(Capsule())
    }

    // MARK: - What the stamp will say

    /// The live stamp, exactly the facts printed on the proof copy. Always visible: the time is always printed.
    private var telemetry: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Formatters.hudStamp(timeline.date, timeZoneID: TimeZone.current.identifier))
                    .font(.system(.footnote, design: .monospaced).weight(.semibold))
                if burnInLocation {
                    Text(verbatim: placeLine)
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.black.opacity(0.40), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, BC.Space.md)
        .accessibilityElement(children: .combine)
    }

    private var placeLine: String {
        guard let fix = location.location, fix.horizontalAccuracy >= 0 else { return L("evidence.noLocation") }
        let accuracy = String(format: "±%.0f m", locale: Locale(identifier: "en_US_POSIX"), fix.horizontalAccuracy)
        if let address = location.address, !address.isEmpty { return "\(address) · \(accuracy)" }
        return "\(Formatters.coordinateDMS(fix.coordinate.latitude, fix.coordinate.longitude)) · \(accuracy)"
    }

    /// Ideas for this room. Suggestions only: tapping one marks it, nothing is ever required.
    private var shotStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(shotAngles.enumerated()), id: \.offset) { index, label in
                    let current = index == selectedAngleIndex
                    Button {
                        Haptics.selection()
                        withAnimation(BC.Motion.snappySpring) { selectedAngleIndex = index }
                    } label: {
                        Text(verbatim: label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .frame(minHeight: 44)
                            .background(current ? Color.white.opacity(0.28) : .black.opacity(0.34), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current ? .isSelected : [])
                }
                if let next = activeStay?.nextOpenRoom(for: phase, after: room) {
                    Button {
                        Haptics.selection()
                        withAnimation(BC.Motion.snappySpring) { select(next) }
                    } label: {
                        HStack(spacing: 5) {
                            Text(verbatim: next.displayName)
                            Image(systemName: "arrow.forward")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(BC.Color.oat, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(L("capture.nextRoom")): \(next.displayName)"))
                }
            }
            .padding(.horizontal, BC.Space.md)
        }
    }

    // MARK: - Zoom and mode

    private var zoomAndModeRow: some View {
        GlassGroup(spacing: 10) {
            HStack(spacing: BC.Space.sm) {
                if !camera.isFrontCamera {
                    HStack(spacing: 0) {
                        if camera.supportsUltraWide { zoomChip(0.5, label: ".5×") }
                        zoomChip(1.0, label: "1×")
                        zoomChip(2.0, label: "2×")
                    }
                    .padding(.horizontal, 3)
                    .cameraGlass(Capsule())
                }
                if !camera.isRecording {
                    HStack(spacing: 0) {
                        modeChip(.photo, title: L("capture.photo"))
                        modeChip(.video, title: L("capture.video"))
                    }
                    .padding(.horizontal, 3)
                    .cameraGlass(Capsule())
                    .disabled(recordingBusy || exposing)
                }
            }
        }
    }

    private func zoomChip(_ factor: CGFloat, label: String) -> some View {
        let active = abs(camera.displayZoom - factor) < 0.05
        return Button {
            Haptics.selection()
            camera.setZoom(factor)
        } label: {
            Text(verbatim: label)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(active ? .yellow : .white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func modeChip(_ target: CameraController.Mode, title: String) -> some View {
        let active = camera.mode == target
        return Button {
            guard camera.mode != target else { return }
            Haptics.selection()
            withAnimation(BC.Motion.snappySpring) { camera.mode = target }
        } label: {
            Text(verbatim: title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background {
                    if active {
                        Capsule()
                            .fill(.white.opacity(0.26))
                            .padding(.vertical, 4)
                            .matchedGeometryEffect(id: "cameraMode", in: modeNamespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Shutter row

    private var bottomControls: some View {
        HStack {
            Button {
                guard let lastCapture else { return }
                Haptics.tap()
                inspectingCapture = lastCapture
            } label: {
                lastThumb.frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)
            .disabled(lastCapture == nil || camera.isRecording)
            .accessibilityLabel(Text(verbatim: pipeline.inFlight > 0 ? L("capture.saving") : L("evidence.details")))

            Spacer()
            shutter
            Spacer()

            CameraRoundButton(symbol: "arrow.triangle.2.circlepath", label: L("capture.flip")) {
                Haptics.selection()
                camera.toggleCamera()
            }
            .frame(width: 56, height: 56)
            .disabled(camera.isRecording || recordingBusy || exposing)
        }
        .padding(.horizontal, BC.Space.xxl)
        .padding(.vertical, BC.Space.sm)
    }

    /// The last picture, and the honest state of saving: a spinner until it is sealed, then a green check.
    private var lastThumb: some View {
        ZStack {
            if let lastCapture {
                CaptureThumb(capture: lastCapture, size: 56)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.14))
                Image(systemName: "photo.on.rectangle").foregroundStyle(.white.opacity(0.6))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Group {
                if pipeline.inFlight > 0 {
                    ProgressView().controlSize(.mini).tint(.white).padding(4).background(.black.opacity(0.75), in: Circle())
                } else if lastCapture != nil {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(BC.Color.sealed)
                        .background(Circle().fill(.black).padding(2))
                        .symbolEffect(.bounce, value: savedPulse)
                }
            }
            .offset(x: 5, y: 5)
        }
    }

    private var shutter: some View {
        Button(action: shutterTapped) {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                if camera.mode == .video {
                    RoundedRectangle(cornerRadius: camera.isRecording ? 8 : 31, style: .continuous)
                        .fill(BC.Color.danger)
                        .frame(width: camera.isRecording ? 32 : 62, height: camera.isRecording ? 32 : 62)
                } else {
                    Circle().fill(.white).frame(width: exposing ? 56 : 64, height: exposing ? 56 : 64)
                }
            }
            .contentShape(Circle())
            .animation(BC.Motion.snappySpring, value: camera.isRecording)
            .animation(BC.Motion.snappySpring, value: exposing)
        }
        .buttonStyle(FabPressStyle())
        .disabled(!cameraReady || camera.isInterrupted)
        .opacity(cameraReady ? 1 : 0.4)
        .accessibilityLabel(Text(verbatim: camera.isRecording ? L("capture.stopRecording") : (camera.mode == .photo ? L("capture.photo") : L("capture.video"))))
    }

    // MARK: - Choosing where pictures go

    private func select(_ target: Room?) {
        room = target
    }

    private func choose(_ stay: Stay?) {
        Haptics.selection()
        withAnimation(BC.Motion.snappySpring) {
            activeStay = stay
            if let stay { phase = stay.suggestedPhase() }
            room = prefersFreeform ? nil : stay?.nextOpenRoom(for: phase)
        }
    }

    private func toggleSkip(_ target: Room) {
        Haptics.selection()
        target.skipped.toggle()
        try? modelContext.save()
        guard target.skipped else { return }
        withAnimation(BC.Motion.snappySpring) {
            select(activeStay?.nextOpenRoom(for: phase, after: target))
        }
    }

    private func addRoom(_ template: RoomTemplate, to stay: Stay) {
        let created = Room(template: template, order: (stay.rooms.map(\.order).max() ?? -1) + 1)
        modelContext.insert(created)
        created.stay = stay
        try? modelContext.save()
        Haptics.success()
        withAnimation(BC.Motion.snappySpring) {
            prefersFreeform = false
            select(created)
        }
    }

    private func loadGhostOverlayImage() async {
        guard let target = activeGhostCapture else {
            ghostImage = nil
            return
        }
        // Prefer the untouched original, so the overlay shows the room and not the evidence stamp.
        let url = target.originalURL ?? target.fileURL
        ghostImage = await Task.detached(priority: .userInitiated) { Thumbnails.photo(at: url, maxPixel: 1200) }.value
    }

    // MARK: - Shutter

    private func shutterTapped() {
        if camera.isRecording {
            Haptics.tap()
            camera.stopRecording()
            return
        }
        guard cameraReady, !recordingBusy, !exposing else { return }

        // No plan and the free photo already taken (or on its way): this is the moment for the plans.
        let free = store.plan == nil
        if !FreeProof.allowsCapture(plan: store.plan) || (free && (camera.mode == .video || pipeline.inFlight > 0)) {
            Haptics.tap()
            showingPaywall = true
            return
        }
        guard StorageGuard.canCapture(video: camera.mode == .video,
                                      freeBytes: StorageGuard.freeBytes(at: EvidenceStore.shared.directory)) else {
            Haptics.error()
            errorMessage = L("capture.lowStorage")
            return
        }

        let stay = activeStay ?? QuickCapture.stay(in: modelContext)
        activeStay = stay
        withAnimation(BC.Motion.snappySpring) {
            showingTray = false
            showingPhotosOffer = false
        }
        sessionShotCount += 1
        let entry = PendingCapture.now(
            kind: camera.mode == .photo ? .photo : .video,
            stay: stay, room: room, phase: phase,
            location: location.location, heading: location.heading, address: location.address,
            pitch: level.attitudePitchDegrees, roll: level.attitudeRollDegrees,
            clock: TimeAuthority.shared.reading(), burnInLocation: burnInLocation,
            sessionID: sessionID, shot: sessionShotCount
        )
        if camera.mode == .photo {
            takePhoto(entry, stay: stay, room: room, free: free)
        } else {
            startVideo(entry, stay: stay, room: room)
        }
    }

    /// The shutter is free again as soon as the camera has the picture; stamping and sealing go on behind it.
    private func takePhoto(_ entry: PendingCapture, stay: Stay, room: Room?, free: Bool) {
        Haptics.shutter()
        exposing = true
        withAnimation(.easeOut(duration: 0.05)) { flash = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            withAnimation(.easeIn(duration: 0.16)) { flash = false }
        }
        Task { @MainActor in
            let photo: CapturedPhoto
            do {
                photo = try await camera.capturePhoto(location: entry.location)
                exposing = false
            } catch {
                exposing = false
                Haptics.error()
                errorMessage = error.localizedDescription
                return
            }
            do {
                let saved = try await pipeline.save(photo, entry: entry, stay: stay, room: room, in: modelContext)
                if free { FreeProof.markUsed() }
                sealed(saved)
                if free || firstProof { await presentFinishedProof(saved) }
            } catch {
                Haptics.error()
                // Say which of the two it is: waiting safely in the inbox, or never written because the phone is full.
                errorMessage = pipeline.journal.entry(for: entry.id) != nil ? L("capture.safe") : L("capture.lowStorage")
            }
        }
    }

    private func startVideo(_ draft: PendingCapture, stay: Stay, room: Room?) {
        let id = draft.id
        let context = modelContext
        do {
            let (_, url) = try pipeline.beginRecording(draft)
            Haptics.shutter()
            recordingBusy = true
            camera.startRecording(
                to: url,
                metadata: VideoStamper.metadata(start: .now, latitude: draft.latitude, longitude: draft.longitude),
                onStart: { date, uptime in
                    CapturePipeline.shared.recordingStarted(id, at: date, uptime: uptime)
                    recordingStart = date
                },
                onFinish: { result in
                    recordingStart = nil
                    recordingBusy = false
                    // Runs even when this screen is already closed.
                    Task { @MainActor in
                        if let saved = await CapturePipeline.shared.recordingFinished(id, result: result, stay: stay,
                                                                                     room: room, in: context) {
                            sealed(saved)
                        }
                    }
                }
            )
        } catch {
            Haptics.error()
            errorMessage = L("capture.lowStorage")
        }
    }

    private func sealed(_ capture: Capture) {
        let first = lastCapture == nil
        lastCapture = capture
        savedPulse.toggle()
        Haptics.sealConfirmed()
        UIAccessibility.post(notification: .announcement, argument: L("seal.sealed"))
        withAnimation(BC.Motion.snappySpring) {
            if selectedAngleIndex < shotAngles.count - 1 { selectedAngleIndex += 1 }
            if !photosOfferSeen && !autoSaveToPhotos && store.plan != nil && !firstProof { showingPhotosOffer = true }
        }
        // The full seal moment plays once per visit. After that the check on the thumbnail says it, out of the way.
        guard first else { return }
        sealMomentActive = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            sealMomentActive = false
        }
    }

    private func answerPhotosOffer(_ yes: Bool) {
        Haptics.selection()
        photosOfferSeen = true
        withAnimation(BC.Motion.snappySpring) { showingPhotosOffer = false }
        guard yes else { return }
        Task { @MainActor in
            guard await CaptureRecorder.requestPhotosAccess() else {
                errorMessage = CaptureRecorder.PhotoSaveError.permissionDenied.localizedDescription
                return
            }
            autoSaveToPhotos = true
            // Include what was already taken in this visit.
            for capture in activeStay?.captures ?? [] where capture.sessionID == sessionID && capture.photosSavedAt == nil {
                capture.photosPending = true
            }
            try? modelContext.save()
            await pipeline.copyOwedToPhotos(in: modelContext, askPermission: true)
        }
    }

    /// The "aha" beat: a short, tactile Locking Proof moment (about 0.7 s), then the finished Evidence Card.
    private func presentFinishedProof(_ capture: Capture) async {
        withAnimation(.easeOut(duration: 0.15)) { lockingProof = true }
        Haptics.tap()
        try? await Task.sleep(for: .milliseconds(330))
        Haptics.stepAdvance()
        try? await Task.sleep(for: .milliseconds(370))
        Haptics.success()
        withAnimation(.easeIn(duration: 0.2)) { lockingProof = false }
        inspectingCapture = capture
    }
}

/// Volume buttons and the Camera Control press the shutter, as in Apple's camera (iOS 26 and later).
private struct HardwareShutter: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.onCameraCaptureEvent(isEnabled: enabled, defaultSoundDisabled: false) { event in
                if event.phase == .ended { action() }
            }
        } else {
            content
        }
    }
}

/// Creates the stay that holds a new user's free first photo, named and tagged from the Quick Setup role.
enum FirstProofSetup {
    @MainActor
    static func makeStay(in context: ModelContext) -> Stay {
        let role = UserRole.current ?? .owner
        let stay = Stay(
            name: role.firstStayName,
            type: role == .guest ? .hotel : .rental,
            role: role.stayRole,
            scope: .wholeProperty,
            checkIn: .now,
            checkOut: Date.now.addingTimeInterval(3 * 86_400)
        )
        context.insert(stay)
        for (order, template) in RoomTemplate.coreDefaults.enumerated() {
            let room = Room(template: template, order: order)
            context.insert(room)
            room.stay = stay
        }
        try? context.save()
        return stay
    }
}

/// Short sealing moment shown over the camera after the free first photo.
/// Same emblem as the launch screen: corners close in, the seal check draws, "Locking proof…" becomes "Sealed".
struct LockingProofOverlay: View {
    @State private var closed = false
    @State private var checkProgress: CGFloat = 0
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()

            VStack(spacing: BC.Space.md) {
                ZStack {
                    ViewfinderBracketsShape(cornerLength: 20, cornerRadius: 9)
                        .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .frame(width: 84, height: 84)
                        .scaleEffect(closed ? 1 : 1.35)
                    Circle()
                        .fill(done ? BC.Color.sealed : .white)
                        .frame(width: 40, height: 40)
                        .scaleEffect(closed ? 1 : 0.4)
                    SealCheckmarkShape()
                        .trim(from: 0, to: checkProgress)
                        .stroke(done ? .white : BC.Color.brand, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 18, height: 14)
                }
                .frame(width: 110, height: 110)

                Text(verbatim: done ? L("seal.sealed") : L("firstProof.locking"))
                    .font(.headline)
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                Text(verbatim: L("firstProof.lockingDetail"))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(BC.Space.xl)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .onAppear {
            if reduceMotion {
                closed = true; checkProgress = 1; done = true
                return
            }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { closed = true }
            withAnimation(.easeOut(duration: 0.28).delay(0.2)) { checkProgress = 1 }
            withAnimation(.easeOut(duration: 0.15).delay(0.5)) { done = true }
        }
    }
}
