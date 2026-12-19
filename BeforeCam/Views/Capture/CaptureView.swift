import AVFoundation
import SwiftData
import SwiftUI
import UIKit

/// Full-screen guided forensic camera faithful to the BeforeCam design system:
/// - Core Rooms | Other Areas selector tray
/// - Check-Out Onion-Skin "Ghost Overlay" aligned to exact Check-In framing
/// - Live CoreMotion Horizon Level + toggleable 3x3 Composition Grid
/// - Context-aware shot checklists per room/area type
/// - Live telemetry stamp HUD, cryptographic seal indicator, ultra-wide zoom,
///   flash/torch, camera flip, tap-to-focus, optional Photos auto-save, and haptics.
struct CaptureView: View {
    /// When nil, runs in live Camera Preview mode so users can experience the viewfinder right away.
    let stay: Stay?
    let phase: Phase
    let startRoom: Room?
    /// Opened straight after onboarding for the free "aha" photo: creates the first stay if needed,
    /// and after the photo plays the Locking Proof moment and opens the finished Evidence Card.
    var firstProof: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage("burnInTime") private var burnInTime = true
    @AppStorage("burnInLocation") private var burnInLocation = true
    @AppStorage("cameraGridEnabled") private var gridEnabled = false
    @AppStorage(CaptureRecorder.autoSaveKey) private var autoSaveToPhotos = false

    @StateObject private var camera = CameraController()
    @StateObject private var location = LocationProvider()
    @StateObject private var level = MotionLevelProvider()

    @Namespace private var modeNamespace
    @State private var createdStay: Stay?
    @State private var room: Room?
    @State private var trayCategory: RoomCategory = .core
    @State private var showingRoomTray = false
    @State private var busy = false
    @State private var lastCapture: Capture?
    @State private var inspectingCapture: Capture?
    @State private var flash = false
    @State private var sealPulse = false
    @State private var recentSealLabel: String?
    @State private var sealMomentActive = false
    @State private var errorMessage: String?
    @State private var recordingStart: Date?
    @State private var focusPoint: CGPoint?
    @State private var selectedAngleIndex = 0
    @State private var showingPaywall = false
    @State private var showingNewStay = false
    @State private var lockingProof = false

    // Check-Out Ghost Overlay state
    @State private var ghostEnabled = true
    @State private var ghostOpacity: Double = 0.30
    @State private var ghostIndex: Int = 0
    @State private var ghostImage: UIImage?

    // One camera session = one walkthrough. Shots are numbered inside it for the session log.
    @State private var sessionID = UUID().uuidString
    @State private var sessionShotCount = 0

    private var effectiveStay: Stay? {
        createdStay ?? stay
    }

    private var shotAngles: [String] {
        room?.suggestedShots ?? [L("shot.wide"), L("shot.floor"), L("shot.walls"), L("shot.furniture"), L("shot.close_up")]
    }

    private var currentRoomCaptures: Int {
        guard let activeStay = effectiveStay, let room else { return 0 }
        return activeStay.captures(in: room, phase: phase).count
    }

    private var checkInReferencePhotos: [Capture] {
        guard phase != .checkIn, let activeStay = effectiveStay, let room else { return [] }
        return activeStay.captures(in: room, phase: .checkIn).filter { $0.kind == .photo }
    }

    private var activeGhostCapture: Capture? {
        let refs = checkInReferencePhotos
        guard !refs.isEmpty else { return nil }
        let safeIndex = max(0, min(ghostIndex, refs.count - 1))
        return refs[safeIndex]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            preview

            if camera.isAuthorized && camera.isAvailable {
                if gridEnabled {
                    ruleOfThirdsGrid
                }
                viewfinderOverlay
                if level.isAvailable {
                    horizonLevelIndicator
                }
            }

            // Seal moment (5.7). Non-blocking; `.id` remounts it on every seal so each capture plays in full.
            SealMomentOverlay(active: sealMomentActive)
                .id(sessionShotCount)

            if flash {
                Color.white.opacity(0.85)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            if lockingProof {
                LockingProofOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }

            VStack(spacing: 0) {
                topBar

                if camera.isAuthorized && camera.isAvailable {
                    if camera.isRecording, let start = recordingStart {
                        recordingTimerBadge(since: start)
                            .padding(.top, BC.Space.xs)
                    } else if let recentSealLabel {
                        sealedToast(recentSealLabel)
                            .padding(.top, BC.Space.xs)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        hintPill
                            .padding(.top, BC.Space.xs)
                    }

                    if !checkInReferencePhotos.isEmpty {
                        ghostControlPill
                            .padding(.top, 6)
                            .transition(.opacity)
                        if ghostEnabled && checkInReferencePhotos.count > 1 {
                            ghostReferenceStrip
                                .padding(.top, 6)
                                .transition(.opacity)
                        }
                    }
                }

                Spacer(minLength: 0)

                if camera.isAuthorized && camera.isAvailable {
                    telemetryAndSealRow
                        .padding(.horizontal, BC.Space.md)
                        .padding(.bottom, BC.Space.sm)

                    shotChecklistStrip
                        .padding(.horizontal, BC.Space.md)
                        .padding(.bottom, BC.Space.sm)

                    zoomAndModeRow
                        .padding(.bottom, BC.Space.sm)
                }

                bottomControls
            }
        }
        .statusBarHidden()
        .task {
            if firstProof, effectiveStay == nil, FreeProof.allowsCapture(plan: store.plan) {
                createdStay = FirstProofSetup.makeStay(in: modelContext)
            }
            if let activeStay = effectiveStay {
                let picked = startRoom ?? firstUncapturedRoom(in: activeStay)
                room = picked
                trayCategory = picked?.category ?? .core
            }
            location.start()
            level.start()
            TimeAuthority.shared.beginSession()
            await camera.start()
        }
        .task(id: activeGhostCapture?.id) {
            await loadGhostOverlayImage()
        }
        .onChange(of: room?.id) { _, _ in
            ghostIndex = 0
            selectedAngleIndex = min(currentRoomCaptures, max(0, shotAngles.count - 1))
            if let cat = room?.category {
                trayCategory = cat
            }
        }
        .onDisappear {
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
        .sheet(isPresented: $showingNewStay) {
            NewStaySheet { newlyCreated in
                createdStay = newlyCreated
                let picked = newlyCreated.orderedRooms.first
                room = picked
                trayCategory = picked?.category ?? .core
            }
            .environmentObject(store)
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Live Preview, Ghost Overlay, Grid & Level

    @ViewBuilder private var preview: some View {
        if camera.isAuthorized && camera.isAvailable {
            ZStack {
                CameraPreview(session: camera.session) { viewPoint, devicePoint in
                    camera.focus(at: devicePoint)
                    Haptics.selection()
                    withAnimation(BC.Motion.snappySpring) {
                        focusPoint = viewPoint
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1100))
                        withAnimation(.easeOut(duration: 0.35)) {
                            focusPoint = nil
                        }
                    }
                }
                .ignoresSafeArea()

                // Check-Out Ghost Overlay matching Check-In framing
                if ghostEnabled, let ghostImage {
                    Image(uiImage: ghostImage)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea()
                        .opacity(ghostOpacity)
                        .allowsHitTesting(false)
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
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))

                    let y = h * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.8)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var horizonLevelIndicator: some View {
        ZStack {
            // Fixed center reference ticks
            HStack(spacing: 48) {
                Rectangle()
                    .fill(level.isLevel ? BC.Color.sealed : Color.white.opacity(0.55))
                    .frame(width: 10, height: 1.5)
                Rectangle()
                    .fill(level.isLevel ? BC.Color.sealed : Color.white.opacity(0.55))
                    .frame(width: 10, height: 1.5)
            }
            // Live rotating horizon bar
            Capsule()
                .fill(level.isLevel ? BC.Color.sealed : Color.white.opacity(0.85))
                .frame(width: level.isLevel ? 44 : 36, height: 2.2)
                .rotationEffect(.degrees(-level.rollDegrees))
                .shadow(color: level.isLevel ? BC.Color.sealed.opacity(0.7) : .black.opacity(0.4), radius: 3)
        }
        .offset(y: -36)
        .allowsHitTesting(false)
    }

    private var viewfinderOverlay: some View {
        ViewfinderBracketsShape(cornerLength: 32, cornerRadius: 14)
            .stroke(
                sealPulse ? BC.Color.sealed : Color.white.opacity(0.75),
                style: StrokeStyle(lineWidth: sealPulse ? 3.5 : 2.2, lineCap: .round, lineJoin: .round)
            )
            .padding(.horizontal, 34)
            .padding(.top, 128)
            .padding(.bottom, 270)
            .animation(.easeOut(duration: 0.25), value: sealPulse)
            .allowsHitTesting(false)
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
                .foregroundStyle(.white.opacity(0.72))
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

    // MARK: - Top Bar & Core / Other Areas Room Selector

    private var topBar: some View {
        VStack(spacing: BC.Space.xs) {
            HStack(spacing: BC.Space.xs) {
                Button {
                    Haptics.selection()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.semibold))
                        .frame(width: 42, height: 42)
                }
                .foregroundStyle(.white)
                .background(.black.opacity(0.45), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
                .accessibilityLabel(Text(verbatim: L("action.close")))

                Spacer(minLength: 4)

                // Central Room / Mode Pill
                Button {
                    guard effectiveStay != nil else { return }
                    Haptics.selection()
                    withAnimation(BC.Motion.snappySpring) {
                        showingRoomTray.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if let room {
                            Image(systemName: room.symbol)
                                .font(.footnote.weight(.semibold))
                            Text(verbatim: room.displayName)
                                .lineLimit(1)
                            Text(verbatim: "·")
                                .foregroundStyle(.white.opacity(0.6))
                            Text(verbatim: "\(currentRoomCaptures)/\(shotAngles.count)")
                                .monospacedDigit()
                            Image(systemName: showingRoomTray ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white.opacity(0.7))
                        } else {
                            Circle().fill(BC.Color.brand).frame(width: 8, height: 8)
                            Text(verbatim: "BeforeCam")
                            Text(verbatim: "·")
                                .foregroundStyle(.white.opacity(0.6))
                            Text(verbatim: L("capture.photo"))
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(.black.opacity(0.45), in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                // Grid Toggle + Flash/Torch Toggle
                HStack(spacing: 6) {
                    Button {
                        Haptics.selection()
                        gridEnabled.toggle()
                    } label: {
                        Image(systemName: "grid")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(gridEnabled ? Color.yellow : .white)
                            .frame(width: 38, height: 38)
                    }
                    .background(.black.opacity(0.45), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))

                    Button {
                        Haptics.selection()
                        camera.flashMode = camera.flashMode.next
                    } label: {
                        Image(systemName: camera.flashMode.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(camera.flashMode == .on ? Color.yellow : .white)
                            .frame(width: 38, height: 38)
                    }
                    .background(.black.opacity(0.45), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
                }
            }

            if showingRoomTray, let activeStay = effectiveStay {
                roomTray(for: activeStay)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, BC.Space.md)
        .padding(.top, BC.Space.xs)
    }

    private func roomTray(for activeStay: Stay) -> some View {
        VStack(spacing: 8) {
            // Core Rooms | Other Areas switch inside Camera
            HStack(spacing: 4) {
                ForEach(RoomCategory.allCases) { cat in
                    let active = trayCategory == cat
                    let count = activeStay.rooms(in: cat).count
                    Button {
                        Haptics.selection()
                        withAnimation(BC.Motion.snappySpring) {
                            trayCategory = cat
                            if let firstInCat = activeStay.rooms(in: cat).first, room?.category != cat {
                                room = firstInCat
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: cat.symbol)
                                .font(.caption2)
                            Text(verbatim: "\(cat.title) (\(count))")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(active ? .black : .white.opacity(0.85))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(active ? Color.white : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(.black.opacity(0.52), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 0.8))

            let items = activeStay.rooms(in: trayCategory)
            if items.isEmpty && trayCategory == .other {
                // Quick-add Other Areas directly from the camera if none exist yet
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: BC.Space.xs) {
                        ForEach([RoomTemplate.keys, .meters, .balcony, .garage, .exterior]) { template in
                            Button {
                                quickAddOtherArea(template, to: activeStay)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.caption2.weight(.bold))
                                    Image(systemName: template.symbol)
                                    Text(verbatim: template.localizedTitle)
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(BC.Color.brand.opacity(0.75), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: BC.Space.xs) {
                            ForEach(items) { item in
                                let done = !activeStay.captures(in: item, phase: phase).isEmpty
                                let active = room?.id == item.id
                                Button {
                                    Haptics.selection()
                                    withAnimation(BC.Motion.snappySpring) {
                                        room = item
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: done ? "checkmark.circle.fill" : item.symbol)
                                            .foregroundStyle(done ? BC.Color.sealed : (active ? .black : .white))
                                        Text(verbatim: item.displayName)
                                    }
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(active ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .frame(height: 34)
                                    .background(active ? Color.white : Color.black.opacity(0.52), in: Capsule())
                                    .overlay(Capsule().stroke(.white.opacity(active ? 0 : 0.22), lineWidth: 1))
                                }
                                .id(item.id)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onChange(of: room?.id) { _, id in
                        guard let id else { return }
                        withAnimation { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
        }
    }

    private var ghostControlPill: some View {
        let count = checkInReferencePhotos.count
        let clamped = max(0, min(ghostIndex, max(0, count - 1)))
        return HStack(spacing: 8) {
            Button {
                Haptics.selection()
                withAnimation(BC.Motion.snappySpring) {
                    ghostEnabled.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: ghostEnabled ? "eye.fill" : "eye.slash")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ghostEnabled ? BC.Color.brand : .white.opacity(0.75))
                    Text(verbatim: L("ghost.label"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)

            if ghostEnabled {
                if count > 1 {
                    HStack(spacing: 4) {
                        Button {
                            Haptics.selection()
                            ghostIndex = (clamped - 1 + count) % count
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                        }
                        Text(verbatim: "\(clamped + 1)/\(count)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                        Button {
                            Haptics.selection()
                            ghostIndex = (clamped + 1) % count
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                        }
                    }
                }

                Slider(value: $ghostOpacity, in: 0.10...0.70)
                    .tint(BC.Color.brand)
                    .frame(width: 78)
                    .accessibilityLabel(Text(verbatim: L("ghost.opacity")))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.black.opacity(0.55), in: Capsule())
        .overlay(Capsule().stroke(ghostEnabled ? BC.Color.brand.opacity(0.7) : .white.opacity(0.2), lineWidth: 1))
    }

    /// The matching "Before" photos of this room. Tap one to lay it over the live viewfinder.
    private var ghostReferenceStrip: some View {
        let refs = checkInReferencePhotos
        let clamped = max(0, min(ghostIndex, max(0, refs.count - 1)))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(refs.enumerated()), id: \.element.id) { index, reference in
                    Button {
                        Haptics.selection()
                        ghostIndex = index
                    } label: {
                        CaptureThumb(capture: reference, size: 44)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(index == clamped ? BC.Color.oat : Color.clear, lineWidth: 2.5)
                            )
                            .opacity(index == clamped ? 1 : 0.7)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(L("ghost.pick")) \(index + 1)"))
                }
            }
            .padding(.horizontal, BC.Space.md)
        }
        .frame(height: 50)
    }

    private var hintPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(verbatim: L("capture.hint.corners"))
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.black.opacity(0.45), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
    }

    private func recordingTimerBadge(since start: Date) -> some View {
        TimelineView(.periodic(from: start, by: 0.5)) { ctx in
            let elapsed = max(0, Int(ctx.date.timeIntervalSince(start)))
            HStack(spacing: 6) {
                Circle()
                    .fill(BC.Color.danger)
                    .frame(width: 8, height: 8)
                Text(verbatim: String(format: "%02d:%02d", elapsed / 60, elapsed % 60))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(BC.Color.danger.opacity(0.85), in: Capsule())
        }
    }

    private func sealedToast(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(BC.Color.sealed)
            Text(verbatim: text)
                .font(.caption.weight(.semibold).monospaced())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.75), in: Capsule())
        .overlay(Capsule().stroke(BC.Color.sealed.opacity(0.8), lineWidth: 1.2))
    }

    // MARK: - Live Forensic Telemetry & Seal Status

    private var telemetryAndSealRow: some View {
        HStack(alignment: .bottom, spacing: BC.Space.sm) {
            if burnInTime {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(verbatim: Formatters.hudStamp(context.date, timeZoneID: TimeZone.current.identifier))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)

                        if burnInLocation {
                            if let addr = location.address, !addr.isEmpty {
                                Text(verbatim: addr)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.95))
                                    .lineLimit(1)
                            }

                            if let loc = location.location, loc.horizontalAccuracy >= 0 {
                                Text(verbatim: Formatters.coordinateDMS(loc.coordinate.latitude, loc.coordinate.longitude)
                                     + String(format: " · ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), loc.horizontalAccuracy))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.88))

                                let headingPart: String = {
                                    guard let h = location.heading else { return "" }
                                    let deg = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
                                    return deg >= 0 ? " · HDG \(Formatters.heading(deg))" : ""
                                }()
                                Text(verbatim: String(format: "ALT %.0f m", locale: Locale(identifier: "en_US_POSIX"), loc.altitude) + headingPart)
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.82))
                            }
                        }

                        Text(verbatim: "\(DeviceInfo.appVersion) · SHA-256")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(.white.opacity(0.16), lineWidth: 0.8)
                    )
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.caption.weight(.bold))
                Text(verbatim: L("seal.sealed"))
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(BC.Color.sealed.opacity(sealPulse ? 1.0 : 0.85), in: Capsule())
            .shadow(color: BC.Color.sealed.opacity(0.45), radius: sealPulse ? 12 : 4)
            .scaleEffect(sealPulse ? 1.08 : 1.0)
            .animation(BC.Motion.snappySpring, value: sealPulse)
        }
    }

    // MARK: - Guided Shot Angles Strip (Tailored Per Space)

    private var shotChecklistStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(shotAngles.enumerated()), id: \.offset) { index, label in
                    let completed = index < currentRoomCaptures
                    let isCurrent = index == selectedAngleIndex
                    Button {
                        Haptics.selection()
                        withAnimation(BC.Motion.snappySpring) {
                            selectedAngleIndex = index
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if completed {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(BC.Color.sealed)
                            }
                            Text(verbatim: label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(completed ? BC.Color.sealed : (isCurrent ? .white : .white.opacity(0.72)))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background {
                            if completed {
                                Capsule().fill(BC.Color.sealed.opacity(0.22))
                            } else if isCurrent {
                                Capsule().fill(.white.opacity(0.22))
                            } else {
                                Capsule().fill(.clear)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(.black.opacity(0.48), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.8))
        }
    }

    // MARK: - Zoom Presets + Custom Glass Photo / Video Toggle

    private var zoomAndModeRow: some View {
        HStack(spacing: BC.Space.sm) {
            if !camera.isFrontCamera {
                HStack(spacing: 2) {
                    if camera.supportsUltraWide {
                        zoomChip(0.5, label: ".5×")
                    }
                    zoomChip(1.0, label: "1×")
                    zoomChip(2.0, label: "2×")
                }
                .padding(3)
                .background(.black.opacity(0.48), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 0.8))
            }

            HStack(spacing: 2) {
                modeChip(.photo, title: L("capture.photo"))
                modeChip(.video, title: L("capture.video"))
            }
            .padding(3)
            .background(.black.opacity(0.48), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.8))
            .disabled(camera.isRecording)
        }
    }

    private func zoomChip(_ factor: CGFloat, label: String) -> some View {
        let active = abs(camera.displayZoom - factor) < 0.05
        return Button {
            Haptics.selection()
            camera.setZoom(factor)
        } label: {
            Text(verbatim: label)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(active ? .yellow : .white.opacity(0.85))
                .frame(width: 34, height: 28)
                .background(active ? .white.opacity(0.2) : .clear, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func modeChip(_ target: CameraController.Mode, title: String) -> some View {
        let active = camera.mode == target
        return Button {
            guard camera.mode != target else { return }
            Haptics.selection()
            withAnimation(BC.Motion.snappySpring) {
                camera.mode = target
            }
        } label: {
            Text(verbatim: title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(active ? .white : .white.opacity(0.68))
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background {
                    if active {
                        Capsule()
                            .fill(.white.opacity(0.24))
                            .matchedGeometryEffect(id: "cameraMode", in: modeNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Liquid Glass Shutter Dock

    private var bottomControls: some View {
        HStack {
            Button {
                if let lastCapture {
                    Haptics.tap()
                    inspectingCapture = lastCapture
                }
            } label: {
                lastThumb
                    .frame(width: 54, height: 54)
            }
            .buttonStyle(.plain)
            .disabled(lastCapture == nil)

            Spacer()

            shutter

            Spacer()

            HStack(spacing: 10) {
                if effectiveStay != nil {
                    Button {
                        Haptics.selection()
                        nextRoom()
                    } label: {
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 44, height: 44)
                            .foregroundStyle(.white)
                            .background(.white.opacity(0.16), in: Circle())
                    }
                    .accessibilityLabel(Text(verbatim: L("capture.nextRoom")))
                }

                Button {
                    Haptics.selection()
                    camera.toggleCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title3.weight(.semibold))
                        .frame(width: 50, height: 50)
                        .foregroundStyle(.white)
                        .background(.white.opacity(0.16), in: Circle())
                }
                .disabled(camera.isRecording)
            }
        }
        .padding(.horizontal, BC.Space.xl)
        .padding(.vertical, 16)
        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: BC.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.xl, style: .continuous)
                .stroke(.white.opacity(0.16), lineWidth: 1)
        )
        .padding(.horizontal, BC.Space.sm)
        .padding(.bottom, BC.Space.xs)
    }

    @ViewBuilder private var lastThumb: some View {
        if let lastCapture {
            CaptureThumb(capture: lastCapture, size: 54)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(BC.Color.sealed)
                        .background(Circle().fill(.white).padding(2))
                        .offset(x: 4, y: 4)
                }
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.14))
                .overlay(
                    Image(systemName: "photo.on.rectangle")
                        .foregroundStyle(.white.opacity(0.45))
                )
        }
    }

    private var shutter: some View {
        Button(action: shutterTapped) {
            ZStack {
                Circle()
                    .stroke(.white, lineWidth: 4)
                    .frame(width: 78, height: 78)
                if camera.mode == .video {
                    RoundedRectangle(cornerRadius: camera.isRecording ? 8 : 30)
                        .fill(BC.Color.danger)
                        .frame(width: camera.isRecording ? 30 : 62, height: camera.isRecording ? 30 : 62)
                } else {
                    Circle()
                        .fill(.white)
                        .frame(width: busy ? 58 : 64, height: busy ? 58 : 64)
                }
            }
            .animation(BC.Motion.snappySpring, value: camera.isRecording)
            .animation(BC.Motion.snappySpring, value: busy)
        }
        .disabled(busy || !camera.isAuthorized || !camera.isAvailable)
        .opacity(busy ? 0.72 : 1)
        .accessibilityLabel(Text(verbatim: camera.mode == .photo ? L("capture.photo") : L("capture.video")))
    }

    // MARK: - Actions

    private func loadGhostOverlayImage() async {
        guard let target = activeGhostCapture else {
            ghostImage = nil
            return
        }
        // Prefer the untouched original, so the overlay shows the room and not the evidence stamp.
        let cleanURL = target.originalURL
        let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            if let cleanURL, let clean = Thumbnails.photo(at: cleanURL, maxPixel: 1200) {
                return clean
            }
            return Thumbnails.image(for: target, maxPixel: 1200)
        }.value
        ghostImage = img
    }

    private func quickAddOtherArea(_ template: RoomTemplate, to activeStay: Stay) {
        let created = Room(template: template, order: (activeStay.rooms.map(\.order).max() ?? -1) + 1)
        modelContext.insert(created)
        created.stay = activeStay
        try? modelContext.save()
        Haptics.success()
        withAnimation(BC.Motion.snappySpring) {
            room = created
        }
    }

    private func shutterTapped() {
        // No plan and the free photo already taken: this is the moment for the plans.
        if !FreeProof.allowsCapture(plan: store.plan) || (store.plan == nil && camera.mode == .video) {
            Haptics.tap()
            showingPaywall = true
            return
        }

        // First ever photo with no stay yet: make one quietly so the shot counts as real evidence.
        if effectiveStay == nil, store.plan == nil {
            let made = FirstProofSetup.makeStay(in: modelContext)
            createdStay = made
            room = made.orderedRooms.first
        }

        // Preview mode (opened directly from floating Camera FAB with no stay yet)
        guard let activeStay = effectiveStay, let room else {
            Haptics.shutter()
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(90))
                withAnimation(.easeIn(duration: 0.2)) { flash = false }
                if store.plan == nil {
                    showingPaywall = true
                } else {
                    showingNewStay = true
                }
            }
            return
        }

        let context = CaptureRecorder.Context(
            location: location.location,
            heading: location.heading,
            address: location.address,
            burnInStamp: burnInTime,
            burnInLocation: burnInLocation,
            pitchDegrees: level.attitudePitchDegrees,
            rollDegrees: level.attitudeRollDegrees,
            clock: TimeAuthority.shared.reading(),
            sessionID: sessionID,
            sessionShot: sessionShotCount + 1
        )
        switch camera.mode {
        case .photo:
            Haptics.shutter()
            busy = true
            withAnimation(.easeOut(duration: 0.07)) { flash = true }
            Task {
                defer { busy = false }
                try? await Task.sleep(for: .milliseconds(75))
                withAnimation(.easeIn(duration: 0.18)) { flash = false }
                do {
                    let data = try await camera.capturePhoto(location: location.location)
                    let wasFree = store.plan == nil
                    let saved = try CaptureRecorder.recordPhoto(
                        data,
                        stay: activeStay,
                        room: room,
                        phase: phase,
                        context: context,
                        in: modelContext
                    )
                    if wasFree { FreeProof.markUsed() }
                    handleCaptureSealed(saved)
                    if wasFree || firstProof {
                        await presentFinishedProof(saved)
                    }
                } catch {
                    Haptics.error()
                    errorMessage = error.localizedDescription
                }
            }
        case .video:
            if camera.isRecording {
                Haptics.tap()
                busy = true
                recordingStart = nil
                Task {
                    defer { busy = false }
                    do {
                        let url = try await camera.stopRecording()
                        let saved = try CaptureRecorder.recordVideo(
                            at: url,
                            stay: activeStay,
                            room: room,
                            phase: phase,
                            context: context,
                            in: modelContext
                        )
                        handleCaptureSealed(saved)
                    } catch {
                        Haptics.error()
                        errorMessage = error.localizedDescription
                    }
                }
            } else {
                Haptics.shutter()
                recordingStart = .now
                camera.startRecording()
            }
        }
    }

    private func handleCaptureSealed(_ capture: Capture) {
        lastCapture = capture
        sessionShotCount += 1
        Haptics.sealConfirmed()
        // Seal moment trigger (5.7). Only the newest seal clears the flag, so a quick second capture is not cut short.
        sealMomentActive = true
        UIAccessibility.post(notification: .announcement, argument: L("seal.sealed"))
        let sealToken = sessionShotCount
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            if sessionShotCount == sealToken { sealMomentActive = false }
        }
        let prefix = String(capture.fileHash.prefix(6))
        let suffix = String(capture.fileHash.suffix(4))
        withAnimation(BC.Motion.snappySpring) {
            sealPulse = true
            recentSealLabel = "#\(capture.sequence) · \(prefix)…\(suffix)"
            if selectedAngleIndex < shotAngles.count - 1 {
                selectedAngleIndex += 1
            }
        }
        if autoSaveToPhotos {
            Task { try? await CaptureRecorder.saveToPhotos(capture) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.3)) { sealPulse = false }
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(.easeOut(duration: 0.35)) { recentSealLabel = nil }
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

    private func nextRoom() {
        guard let activeStay = effectiveStay else { return }
        let rooms = activeStay.orderedRooms
        guard !rooms.isEmpty else { return }
        if let current = room, let index = rooms.firstIndex(where: { $0.id == current.id }) {
            room = rooms[(index + 1) % rooms.count]
        } else {
            room = rooms.first
        }
        selectedAngleIndex = min(currentRoomCaptures, max(0, shotAngles.count - 1))
    }

    private func firstUncapturedRoom(in stay: Stay) -> Room? {
        stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty } ?? stay.orderedRooms.first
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
