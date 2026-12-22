import AVKit
import SwiftData
import SwiftUI

/// One photo or video with full cryptographic verification, real embedded EXIF/optics inspection,
/// hardware Secure Enclave signature verification, and 1-tap lossless Save to Photos.
struct EvidenceDetailView: View {
    @Bindable var capture: Capture

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SubscriptionStore
    @State private var showingPaywall = false
    @Environment(\.dismiss) private var dismiss
    @State private var check: SealCheck?
    @State private var inspection: ForensicImagePackager.InspectionResult?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var confirmDelete = false
    @State private var savingToPhotos = false
    @State private var savedToPhotos = false
    @State private var saveError: String?
    @State private var showingOriginal = false
    @State private var verifying = false
    @ObservedObject private var pipeline = CapturePipeline.shared

    /// Rooms this capture can be filed under. The room is a label, not part of the seal, so moving it breaks nothing.
    private var roomChoices: [Room] { capture.stay?.orderedRooms ?? [] }

    /// The free first proof can be inspected in full, but saving and sharing need a plan.
    private var exportLocked: Bool { store.plan == nil }

    /// Time, place and device, printed on the card like the camera screenshot's stamp.
    private var stampLines: [String] {
        var lines = [Formatters.hudStamp(capture.capturedAt, timeZoneID: capture.timeZoneID)]
        if let lat = capture.latitude, let lon = capture.longitude {
            lines.append(String(format: "%.5f°, %.5f°", locale: Locale(identifier: "en_US_POSIX"), lat, lon))
        } else {
            lines.append(L("evidence.noLocation"))
        }
        lines.append([capture.deviceModel, "BeforeCam \(capture.appVersion)"].filter { !$0.isEmpty }.joined(separator: " · "))
        return lines
    }

    private var shortHash: String {
        guard capture.fileHash.count > 14 else { return capture.fileHash }
        return "\(capture.fileHash.prefix(6))…\(capture.fileHash.suffix(6))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: BC.Space.sm) {
                    media

                    // Side-by-side prominent quick actions right below preview (matching Figma 07)
                    HStack(spacing: BC.Space.sm) {
                        Button {
                            if exportLocked {
                                Haptics.tap()
                                showingPaywall = true
                            } else {
                                Task { await saveToPhotosLibrary() }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if savingToPhotos {
                                    ProgressView().scaleEffect(0.85)
                                } else {
                                    Image(systemName: exportLocked ? "lock.fill" : (savedToPhotos ? "checkmark.circle.fill" : "square.and.arrow.down"))
                                }
                                Text(verbatim: savedToPhotos ? L("evidence.savedToPhotos") : L("evidence.saveToPhotos"))
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(savedToPhotos ? .white : BC.Color.labelPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(savedToPhotos ? BC.Color.sealed : BC.Color.bgSecondary, in: Capsule())
                            .overlay(Capsule().stroke(savedToPhotos ? Color.clear : BC.Color.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(savingToPhotos)

                        if exportLocked {
                            Button {
                                Haptics.tap()
                                showingPaywall = true
                            } label: {
                                shareLabel(locked: true)
                            }
                            .buttonStyle(.plain)
                        } else {
                            ShareLink(item: capture.originalURL ?? capture.fileURL) {
                                shareLabel(locked: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }

            // Soft Emerald Seal Banner Card matching Figma 07-photo-details.jpg
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: BC.Space.sm) {
                        Image(systemName: capture.imported ? "photo.badge.plus" : "checkmark.shield.fill")
                            .font(.title2)
                            .foregroundStyle(capture.imported ? BC.Color.warning : BC.Color.sealed)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: capture.imported ? L("seal.imported") : L("seal.sealedOnDevice"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(capture.imported ? BC.Color.warning : BC.Color.sealed)
                            if !capture.imported {
                                Text(verbatim: "SHA-256 · \(shortHash)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(BC.Color.labelSecondary)
                            }
                        }

                        Spacer(minLength: 4)

                        if !capture.imported {
                            Button {
                                Haptics.tap()
                                Task { await verify() }
                            } label: {
                                Text(verbatim: L("seal.verify"))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(BC.Color.sealed, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(verifying)
                        }
                    }

                    if let check { checkResult(check) }

                    if let inspection, let proof = inspection.proof {
                        HStack(spacing: 6) {
                            Image(systemName: inspection.signatureValid ? "cpu.fill" : "exclamationmark.shield.fill")
                                .font(.caption)
                                .foregroundStyle(inspection.signatureValid ? BC.Color.sealed : BC.Color.danger)
                            Text(verbatim: inspection.signatureValid
                                 ? (proof.hardwareBackedKey ? L("evidence.signature.enclave") : L("evidence.signature.device"))
                                 : L("evidence.signature.invalid"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(BC.Color.labelSecondary)
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(capture.imported ? BC.Color.warningSoft : BC.Color.sealedSoft)
            }
            .sensoryFeedback(trigger: check) { _, result in
                guard let result else { return nil }
                return result == .valid ? .success : .error
            }

            Section(L("evidence.details")) {
                detailRow(L("meta.captured"), symbol: "clock", value: Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID))
                detailRow(L("evidence.source"), symbol: capture.capturedLive ? "camera.fill" : "square.and.arrow.down",
                          value: ReportBuilder.sourceLabel(capture))
                detailRow(L("evidence.timeCheck"),
                          symbol: capture.clockRollbackDetected ? "exclamationmark.triangle" : (capture.timeIsNetworkVerified ? "checkmark.icloud" : "icloud.slash"),
                          value: ReportBuilder.timeLabel(capture)
                            + (capture.clockOffsetSeconds.map { String(format: " (%+.1f s)", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""))
                detailRow("UTC", symbol: "globe", value: Sealer.iso8601.string(from: capture.capturedAt) + " · " + capture.timeZoneID)
                detailRow(L("evidence.uptime"), symbol: "timelapse", value: String(format: "%.3f s", locale: Locale(identifier: "en_US_POSIX"), capture.systemUptime))
                if let shot = capture.sessionShot {
                    detailRow(L("report.walkthrough"), symbol: "list.number", value: "#\(shot)")
                }
                if let seconds = capture.durationSeconds {
                    detailRow(L("evidence.duration"), symbol: "stopwatch", value: ReportBuilder.elapsedLabel(seconds))
                }
                if let recovered = capture.recoveredAt {
                    detailRow(L("evidence.recovered"), symbol: "arrow.clockwise.circle", value: Formatters.dateTime.string(from: recovered))
                }
                if roomChoices.isEmpty {
                    detailRow(L("evidence.room"), symbol: capture.room?.symbol ?? "camera.viewfinder", value: capture.placeTitle)
                } else {
                    Picker(selection: roomSelection) {
                        Text(verbatim: L("capture.free")).tag(UUID?.none)
                        ForEach(roomChoices) { Text(verbatim: $0.displayName).tag(UUID?.some($0.id)) }
                    } label: {
                        Label {
                            Text(verbatim: L("evidence.fileUnder"))
                        } icon: {
                            Image(systemName: "folder").foregroundStyle(BC.Color.labelSecondary)
                        }
                    }
                }
                detailRow(L("evidence.phase"), symbol: "tag", value: L(capture.phase.labelKey))
                if let addr = capture.placeLabel ?? inspection?.proof?.address, !addr.isEmpty {
                    detailRow(L("evidence.address"), symbol: "mappin.and.ellipse", value: addr)
                }
                if let lat = capture.latitude, let lon = capture.longitude {
                    detailRow(
                        L("meta.location"),
                        symbol: "location",
                        value: Formatters.coordinateDMS(lat, lon)
                            + (capture.horizontalAccuracy.map { String(format: " ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "")
                    )
                } else {
                    detailRow(L("meta.location"), symbol: "location.slash", value: L("evidence.noLocation"), secondary: true)
                }
                if let alt = capture.altitude {
                    detailRow(L("report.altitude"), symbol: "mountain.2", value: String(format: "%.1f m", locale: Locale(identifier: "en_US_POSIX"), alt))
                }
                if let heading = capture.heading {
                    detailRow(L("meta.heading"), symbol: "safari", value: Formatters.heading(heading))
                }
                if let pitch = capture.pitchDegrees, let roll = capture.rollDegrees {
                    detailRow(L("evidence.tilt"), symbol: "gyroscope",
                              value: String(format: "%@ %.0f° · %@ %.0f°", locale: Locale(identifier: "en_US_POSIX"),
                                            L("report.pitch"), pitch, L("report.roll"), roll))
                }
                detailRow(
                    L("meta.device"),
                    symbol: "iphone",
                    value: "\(inspection?.proof?.deviceMarketingName ?? capture.deviceModel) (\(capture.deviceModel)) · \(capture.systemVersion)"
                )
                if let optics = inspection?.optics, !optics.conciseLine.isEmpty {
                    detailRow(L("evidence.optics"), symbol: "camera.aperture", value: optics.conciseLine)
                }
                if let lens = inspection?.optics.lensModel, !lens.isEmpty {
                    detailRow(L("evidence.lens"), symbol: "camera.filters", value: lens)
                }
                if !capture.imported {
                    detailRow(L("evidence.sequence"), symbol: "number", value: "#\(capture.sequence)")
                }
                if let rawHash = capture.originalHash ?? inspection?.proof?.rawSensorSHA256 {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(L("evidence.originalHash"), systemImage: "cpu")
                            .font(.subheadline)
                        Text(verbatim: rawHash)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Label(L("meta.hash"), systemImage: "number.square")
                        .font(.subheadline)
                    Text(verbatim: capture.fileHash)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if !capture.imported {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(L("report.chain"), systemImage: "link")
                            .font(.subheadline)
                        Text(verbatim: capture.seal)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }

            Section {
                Toggle(L("compare.newDamage"), isOn: $capture.newDamage)
                TextField(L("evidence.note.placeholder"), text: $capture.note, axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                Text(verbatim: L("evidence.note"))
            } footer: {
                Text(verbatim: L("evidence.note.footer"))
            }

            if capture.newDamage {
                // What a damage claim asks for about the item itself.
                Section {
                    TextField(L("claim.item"), text: $capture.damageItem)
                    TextField(L("claim.purchased"), text: $capture.damagePurchased)
                    TextField(L("claim.cost"), text: $capture.damageCost)
                } header: {
                    Text(verbatim: L("claim.title"))
                } footer: {
                    Text(verbatim: L("claim.footer"))
                }
            }

            if capture.imported {
                Section {
                    Button(L("evidence.delete"), role: .destructive) { confirmDelete = true }
                }
            } else {
                Section {
                } footer: {
                    Text(verbatim: L("evidence.delete.sealedFooter"))
                }
            }
        }
        .animation(BC.Motion.snappySpring, value: capture.newDamage)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(capture.placeTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPaywall) {
            PaywallView().environmentObject(store)
        }
        .task { await load() }
        .onChange(of: showingOriginal) { _, _ in loadPlayer() }
        // The stamped copy is finished in the background; switch to it as soon as it is there.
        .onChange(of: capture.stampedFileName) { _, _ in loadPlayer() }
        .onDisappear { try? modelContext.save() }
        .confirmationDialog(L("evidence.delete"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("evidence.delete"), role: .destructive, action: delete)
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    @ViewBuilder private var media: some View {
        switch capture.kind {
        case .photo:
            if let image {
                VStack(spacing: BC.Space.sm) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
                    .overlay(alignment: .topTrailing) {
                        if !capture.imported { SealedBadge().padding(10) }
                    }
                    .overlay(alignment: .bottomLeading) {
                        // Only when the file itself carries no stamp: two stamps on one picture look forged.
                        if capture.originalFileName == nil || capture.stampFailed {
                            ProofStampStrip(lines: stampLines).padding(10)
                        }
                    }
                stampMissingNote
                }
            } else {
                RoundedRectangle(cornerRadius: BC.Radius.md)
                    .fill(BC.Color.bgGrouped)
                    .frame(height: 280)
                    .overlay { ProgressView() }
            }
        case .video:
            VStack(spacing: BC.Space.sm) {
                VideoPlayer(player: player)
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
                if capture.stampedFileName != nil {
                    Picker(L("evidence.source"), selection: $showingOriginal) {
                        Text(verbatim: L("evidence.stampedCopy")).tag(false)
                        Text(verbatim: L("evidence.original")).tag(true)
                    }
                    .pickerStyle(.segmented)
                } else if pipeline.stamping.contains(capture.id) {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(verbatim: L("evidence.stampingVideo"))
                    }
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                }
                stampMissingNote
            }
        }
    }

    /// Says so when a stamp is missing, instead of leaving it to be found out in a claim.
    @ViewBuilder private var stampMissingNote: some View {
        if capture.stampFailed && !pipeline.stamping.contains(capture.id) {
            Label(L("evidence.stampMissing"), systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(BC.Color.warning)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var roomSelection: Binding<UUID?> {
        Binding(get: { capture.room?.id }, set: { id in
            Haptics.selection()
            capture.room = roomChoices.first { $0.id == id }
            try? modelContext.save()
        })
    }

    private func loadPlayer() {
        guard capture.kind == .video else { return }
        player?.pause()
        player = AVPlayer(url: showingOriginal ? capture.fileURL : capture.presentationURL)
    }

    private func verify() async {
        verifying = true
        defer { verifying = false }
        check = await Sealer.verifyInBackground(capture)
    }

    private func shareLabel(locked: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: locked ? "lock.fill" : "square.and.arrow.up")
            Text(verbatim: L("evidence.shareOriginal"))
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(BC.Color.actionGradient, in: Capsule())
    }

    @ViewBuilder private func checkResult(_ check: SealCheck) -> some View {
        switch check {
        case .valid:
            Label(L("seal.verified"), systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BC.Color.sealed)
        case .fileChanged:
            Label(L("seal.fileChanged"), systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BC.Color.danger)
        case .fileMissing:
            Label(L("seal.fileMissing"), systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BC.Color.danger)
        case .chainBroken, .notSealed:
            Label(L("seal.broken"), systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BC.Color.danger)
        }
    }

    private func detailRow(_ title: String, symbol: String, value: String, secondary: Bool = false) -> some View {
        LabeledContent {
            Text(verbatim: value)
                .foregroundStyle(secondary ? .secondary : .primary)
                .multilineTextAlignment(.trailing)
        } label: {
            Label {
                Text(verbatim: title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(BC.Color.labelSecondary)
            }
        }
    }

    private func load() async {
        let url = capture.fileURL
        switch capture.kind {
        case .photo:
            let result = await Task.detached(priority: .userInitiated) { () -> (UIImage?, ForensicImagePackager.InspectionResult) in
                let data = try? Data(contentsOf: url)
                let ui = data.flatMap { UIImage(data: $0) }
                let inspected = data.map { ForensicImagePackager.inspect(data: $0) }
                    ?? ForensicImagePackager.InspectionResult(proof: nil, optics: .init(), signatureValid: false, hasVisualStamp: false)
                return (ui, inspected)
            }.value
            image = result.0
            inspection = result.1
        case .video:
            loadPlayer()
        }
    }

    private func saveToPhotosLibrary() async {
        Haptics.tap()
        savingToPhotos = true
        defer { savingToPhotos = false }
        do {
            try await CaptureRecorder.saveToPhotos(capture)
            Haptics.success()
            withAnimation(BC.Motion.snappySpring) {
                savedToPhotos = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.4))
                withAnimation { savedToPhotos = false }
            }
        } catch {
            Haptics.error()
            saveError = error.localizedDescription
        }
    }

    private func delete() {
        guard capture.imported else { return }
        EvidenceStore.shared.deleteFiles(of: capture)
        modelContext.delete(capture)
        try? modelContext.save()
        dismiss()
    }
}
