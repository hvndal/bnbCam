import AVFoundation
import SwiftData
import SwiftUI

/// Full-screen guided forensic camera faithful to the BeforeCam design system:
/// corner viewfinder brackets, live telemetry stamp HUD, cryptographic seal indicator,
/// room selector tray, shot angle checklist, ultra-wide zoom, flash/torch, camera flip,
/// tap-to-focus reticle, and crisp tactile haptics.
struct CaptureView: View {
    /// When nil, runs in live Camera Preview mode so users can experience the viewfinder right away.
    let stay: Stay?
    let phase: Phase
    let startRoom: Room?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage("burnInTime") private var burnInTime = true

    @StateObject private var camera = CameraController()
    @StateObject private var location = LocationProvider()

    @Namespace private var modeNamespace
    @State private var room: Room?
    @State private var showingRoomTray = false
    @State private var busy = false
    @State private var lastCapture: Capture?
    @State private var inspectingCapture: Capture?
    @State private var flash = false
    @State private var sealPulse = false
    @State private var recentSealLabel: String?
    @State private var errorMessage: String?
    @State private var recordingStart: Date?
    @State private var focusPoint: CGPoint?
    @State private var selectedAngleIndex = 0
    @State private var showingPaywall = false
    @State private var showingNewStay = false

    private let shotAngles = ["Wide", "Floor", "Walls", "Furniture", "Close-ups"]

    private var currentRoomCaptures: Int {
        guard let stay, let room else { return 0 }
        return stay.captures(in: room, phase: phase).count
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            preview

            if camera.isAuthorized && camera.isAvailable {
                viewfinderOverlay
            }

            if flash {
                Color.white.opacity(0.85)
                    .ignoresSafeArea()
                    .transition(.opacity)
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
            if let stay {
                room = startRoom ?? firstUncapturedRoom(in: stay)
            }
            location.start()
            await camera.start()
        }
        .onDisappear {
            camera.stop()
            location.stop()
        }
        .sheet(item: $inspectingCapture) { capture in
            NavigationStack {
                EvidenceDetailView(capture: capture)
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
            NewStaySheet().environmentObject(store)
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Live Preview & Focus Reticle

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

    // MARK: - Top Bar & Room Selector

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

                // Central Room / Mode Pill matching Figma 06-camera.jpg
                Button {
                    guard stay != nil else { return }
                    Haptics.selection()
                    withAnimation(BC.Motion.snappySpring) {
                        showingRoomTray.toggle()
                    }
                } label: {
                    HStack(spacing: 7) {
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

                // Flash / Torch Toggle
                Button {
                    Haptics.selection()
                    camera.flashMode = camera.flashMode.next
                } label: {
                    Image(systemName: camera.flashMode.symbol)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(camera.flashMode == .on ? Color.yellow : .white)
                        .frame(width: 42, height: 42)
                }
                .background(.black.opacity(0.45), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 1))
            }

            if showingRoomTray, let stay {
                roomChips(for: stay)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, BC.Space.md)
        .padding(.top, BC.Space.xs)
    }

    private func roomChips(for stay: Stay) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BC.Space.xs) {
                    ForEach(stay.orderedRooms) { item in
                        let done = !stay.captures(in: item, phase: phase).isEmpty
                        let active = room?.id == item.id
                        Button {
                            Haptics.selection()
                            withAnimation(BC.Motion.snappySpring) {
                                room = item
                                selectedAngleIndex = min(stay.captures(in: item, phase: phase).count, shotAngles.count - 1)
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
                            .background(active ? Color.white : Color.black.opacity(0.5), in: Capsule())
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

    // MARK: - Live Forensic Telemetry & Seal Status (Figma 06-camera.jpg)

    private var telemetryAndSealRow: some View {
        HStack(alignment: .bottom, spacing: BC.Space.sm) {
            if burnInTime {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(verbatim: Formatters.hudStamp(context.date, timeZoneID: TimeZone.current.identifier))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)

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

            // Live emerald Seal badge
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

    // MARK: - Guided Shot Angles Strip (Figma 06-camera.jpg)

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
            // Left: Last sealed thumbnail (tappable to verify immediately)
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

            // Right: Flip Camera + Next Room
            HStack(spacing: 10) {
                if stay != nil {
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

    private func shutterTapped() {
        // Preview mode (opened directly from floating Camera FAB with no stay yet)
        guard let stay, let room else {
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
            burnInStamp: burnInTime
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
                    let saved = try CaptureRecorder.recordPhoto(
                        data,
                        stay: stay,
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
                            stay: stay,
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
        Haptics.sealConfirmed()
        let prefix = String(capture.fileHash.prefix(6))
        let suffix = String(capture.fileHash.suffix(4))
        withAnimation(BC.Motion.snappySpring) {
            sealPulse = true
            recentSealLabel = "#\(capture.sequence) · \(prefix)…\(suffix)"
            if selectedAngleIndex < shotAngles.count - 1 {
                selectedAngleIndex += 1
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.3)) { sealPulse = false }
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(.easeOut(duration: 0.35)) { recentSealLabel = nil }
        }
    }

    private func nextRoom() {
        guard let stay else { return }
        let rooms = stay.orderedRooms
        guard !rooms.isEmpty else { return }
        if let current = room, let index = rooms.firstIndex(where: { $0.id == current.id }) {
            room = rooms[(index + 1) % rooms.count]
        } else {
            room = rooms.first
        }
        selectedAngleIndex = min(currentRoomCaptures, shotAngles.count - 1)
    }

    private func firstUncapturedRoom(in stay: Stay) -> Room? {
        stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty } ?? stay.orderedRooms.first
    }
}
