import AVFoundation
import SwiftData
import SwiftUI

/// Full-screen guided capture: pick a room, shoot, and every shot is sealed on the spot.
struct CaptureView: View {
    let stay: Stay
    let phase: Phase
    let startRoom: Room?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @AppStorage("burnInTime") private var burnInTime = true

    @StateObject private var camera = CameraController()
    @StateObject private var location = LocationProvider()

    @State private var room: Room?
    @State private var busy = false
    @State private var lastCapture: Capture?
    @State private var flash = false
    @State private var errorMessage: String?
    @State private var recordingStart: Date?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            preview
            if flash { Color.white.ignoresSafeArea().transition(.opacity) }
            VStack(spacing: 0) {
                topBar
                Spacer()
                if camera.isAuthorized && camera.isAvailable {
                    hint
                }
                bottomControls
            }
        }
        .statusBarHidden()
        .task {
            room = startRoom ?? firstUncapturedRoom()
            location.start()
            await camera.start()
        }
        .onDisappear {
            camera.stop()
            location.stop()
        }
        .alert("capture.error.title", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Preview

    @ViewBuilder private var preview: some View {
        if camera.isAuthorized && camera.isAvailable {
            CameraPreview(session: camera.session)
                .ignoresSafeArea()
                .overlay(alignment: .bottomLeading) {
                    if burnInTime {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: stampText(context.date))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color(red: 0.95, green: 0.66, blue: 0))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
                                .padding(.leading, BC.Space.md)
                                .padding(.bottom, 210)
                        }
                    }
                }
        } else {
            unavailableState
        }
    }

    private var unavailableState: some View {
        VStack(spacing: BC.Space.md) {
            Image(systemName: camera.isAuthorized ? "camera.metering.unknown" : "camera.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.8))
            Text(camera.isAuthorized ? "capture.unavailable.title" : "capture.denied.title")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            Text(camera.isAuthorized ? "capture.unavailable.body" : "capture.denied.body")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
            if !camera.isAuthorized {
                Button("settings.openSystem") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 260)
            }
        }
        .padding(BC.Space.xxl)
    }

    // MARK: - Chrome

    private var topBar: some View {
        VStack(spacing: BC.Space.sm) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                }
                .foregroundStyle(.white)
                .glassCard(radius: 20)
                .accessibilityLabel(Text("action.close"))

                Spacer()

                HStack(spacing: 6) {
                    Circle().fill(phase.tint).frame(width: 8, height: 8)
                    Text(phase.label)
                    Text(verbatim: "·")
                    Text(verbatim: progressText(captured: stay.capturedRoomCount(for: phase), total: stay.rooms.count))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, BC.Space.sm)
                .frame(height: 40)
                .glassCard(radius: 20)

                Spacer()

                sealBadge
            }
            roomChips
        }
        .padding(.horizontal, BC.Space.md)
        .padding(.top, BC.Space.xs)
    }

    private var sealBadge: some View {
        Image(systemName: lastCapture == nil ? "checkmark.shield" : "checkmark.shield.fill")
            .font(.headline)
            .foregroundStyle(lastCapture == nil ? .white : BC.Color.sealed)
            .frame(width: 40, height: 40)
            .glassCard(radius: 20)
            .accessibilityLabel(Text("seal.sealedOnDevice"))
    }

    private var roomChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BC.Space.xs) {
                    ForEach(stay.orderedRooms) { item in
                        let done = !stay.captures(in: item, phase: phase).isEmpty
                        Button { room = item } label: {
                            HStack(spacing: 6) {
                                Image(systemName: done ? "checkmark.circle.fill" : item.symbol)
                                    .foregroundStyle(done ? BC.Color.sealed : .white)
                                Text(verbatim: item.displayName)
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(room?.id == item.id ? .black : .white)
                            .padding(.horizontal, BC.Space.sm)
                            .frame(height: 36)
                            .background {
                                if room?.id == item.id { Capsule().fill(.white) }
                            }
                        }
                        .glassCard(radius: 18)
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

    private var hint: some View {
        HStack(spacing: BC.Space.xs) {
            Image(systemName: "viewfinder")
            Text("capture.hint.corners")
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.white)
        .padding(.horizontal, BC.Space.md)
        .padding(.vertical, BC.Space.xs)
        .glassCard(radius: 16)
        .padding(.bottom, BC.Space.md)
    }

    private var bottomControls: some View {
        VStack(spacing: BC.Space.md) {
            Picker("", selection: $camera.mode) {
                Text("capture.photo").tag(CameraController.Mode.photo)
                Text("capture.video").tag(CameraController.Mode.video)
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
            .disabled(camera.isRecording)

            HStack {
                lastThumb
                    .frame(width: 56, height: 56)
                Spacer()
                shutter
                Spacer()
                Button { nextRoom() } label: {
                    Image(systemName: "arrow.right")
                        .font(.title3.weight(.semibold))
                        .frame(width: 56, height: 56)
                }
                .foregroundStyle(.white)
                .glassCard(radius: 28)
                .accessibilityLabel(Text("capture.nextRoom"))
            }
        }
        .padding(.horizontal, BC.Space.xl)
        .padding(.top, BC.Space.md)
        .padding(.bottom, BC.Space.xl)
        .glassCard(radius: BC.Radius.xl)
        .padding(.horizontal, BC.Space.xs)
    }

    @ViewBuilder private var lastThumb: some View {
        if let lastCapture {
            CaptureThumb(capture: lastCapture, size: 56)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(BC.Color.sealed)
                        .background(Circle().fill(.white).padding(2))
                        .offset(x: 4, y: 4)
                }
        } else {
            RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.15))
        }
    }

    private var shutter: some View {
        Button(action: shutterTapped) {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                if camera.mode == .video {
                    RoundedRectangle(cornerRadius: camera.isRecording ? 8 : 30)
                        .fill(BC.Color.danger)
                        .frame(width: camera.isRecording ? 32 : 62, height: camera.isRecording ? 32 : 62)
                } else {
                    Circle().fill(.white).frame(width: 64, height: 64)
                }
            }
            .animation(.spring(duration: 0.25), value: camera.isRecording)
        }
        .disabled(busy || room == nil || !camera.isAuthorized || !camera.isAvailable)
        .opacity(busy ? 0.6 : 1)
        .accessibilityLabel(Text(camera.mode == .photo ? "capture.photo" : "capture.video"))
        .sensoryFeedback(.impact, trigger: lastCapture?.id)
        .sensoryFeedback(.impact(weight: .medium), trigger: camera.isRecording)
        .sensoryFeedback(.selection, trigger: room?.id)
        .sensoryFeedback(trigger: errorMessage) { _, message in message == nil ? nil : .error }
    }

    // MARK: - Actions

    private func shutterTapped() {
        guard let room else { return }
        let context = CaptureRecorder.Context(location: location.location, heading: location.heading)
        switch camera.mode {
        case .photo:
            busy = true
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            Task {
                defer { busy = false }
                try? await Task.sleep(for: .milliseconds(80))
                withAnimation(.easeIn(duration: 0.2)) { flash = false }
                do {
                    let data = try await camera.capturePhoto(location: location.location)
                    lastCapture = try CaptureRecorder.recordPhoto(data, stay: stay, room: room, phase: phase,
                                                                  context: context, in: modelContext)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        case .video:
            if camera.isRecording {
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let url = try await camera.stopRecording()
                        lastCapture = try CaptureRecorder.recordVideo(at: url, stay: stay, room: room, phase: phase,
                                                                      context: context, in: modelContext)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } else {
                camera.startRecording()
            }
        }
    }

    private func nextRoom() {
        let rooms = stay.orderedRooms
        guard !rooms.isEmpty else { return }
        if let current = room, let index = rooms.firstIndex(where: { $0.id == current.id }) {
            room = rooms[(index + 1) % rooms.count]
        } else {
            room = rooms.first
        }
    }

    private func firstUncapturedRoom() -> Room? {
        stay.orderedRooms.first { stay.captures(in: $0, phase: phase).isEmpty } ?? stay.orderedRooms.first
    }

    private func stampText(_ date: Date) -> String {
        var parts = [Formatters.stamp(date, timeZoneID: TimeZone.current.identifier)]
        if let loc = location.location, loc.horizontalAccuracy >= 0 {
            parts.append(Formatters.coordinate(loc.coordinate.latitude, loc.coordinate.longitude))
        }
        return parts.joined(separator: "  ")
    }
}
