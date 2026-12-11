import AVKit
import SwiftData
import SwiftUI

/// One photo or video with full cryptographic verification, real embedded EXIF/optics inspection,
/// hardware Secure Enclave signature verification, and 1-tap lossless Save to Photos.
struct EvidenceDetailView: View {
    @Bindable var capture: Capture

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var check: SealCheck?
    @State private var inspection: ForensicImagePackager.InspectionResult?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var confirmDelete = false
    @State private var savingToPhotos = false
    @State private var savedToPhotos = false
    @State private var saveError: String?

    var body: some View {
        List {
            Section {
                media
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                HStack {
                    statusPill
                    Spacer()
                    if !capture.imported {
                        Button(L("seal.verify")) {
                            Haptics.tap()
                            check = Sealer.verify(capture)
                            if capture.kind == .photo {
                                inspection = ForensicImagePackager.inspect(fileURL: capture.fileURL)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                if let check { checkResult(check) }
                if let inspection, let proof = inspection.proof {
                    HStack(spacing: 8) {
                        Image(systemName: inspection.signatureValid ? "cpu.fill" : "exclamationmark.shield.fill")
                            .foregroundStyle(inspection.signatureValid ? BC.Color.sealed : BC.Color.danger)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: inspection.signatureValid
                                 ? (proof.hardwareBackedKey ? "Secure Enclave ECDSA P-256 · Verified" : "Device ECDSA P-256 · Verified")
                                 : "Embedded Signature Invalid")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(inspection.signatureValid ? BC.Color.sealed : BC.Color.danger)
                            Text(verbatim: "EXIF + IPTC + GPS embedded inside image file")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .sensoryFeedback(trigger: check) { _, result in
                guard let result else { return nil }
                return result == .valid ? .success : .error
            }

            Section(L("evidence.details")) {
                row(L("meta.captured"), value: Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID))
                row("Uptime", value: String(format: "%.3f s", locale: Locale(identifier: "en_US_POSIX"), capture.systemUptime))
                if let room = capture.room {
                    row(L("evidence.room"), value: room.displayName)
                }
                LabeledContent(L("evidence.phase")) { Text(verbatim: L(capture.phase.labelKey)) }
                if let addr = inspection?.proof?.address, !addr.isEmpty {
                    row("Address", value: addr)
                }
                if let lat = capture.latitude, let lon = capture.longitude {
                    row(L("meta.location"), value: Formatters.coordinateDMS(lat, lon)
                        + (capture.horizontalAccuracy.map { String(format: " ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""))
                } else {
                    LabeledContent(L("meta.location")) { Text(verbatim: L("evidence.noLocation")).foregroundStyle(.secondary) }
                }
                if let alt = capture.altitude {
                    row("Altitude", value: String(format: "%.1f m", locale: Locale(identifier: "en_US_POSIX"), alt))
                }
                if let heading = capture.heading {
                    row(L("meta.heading"), value: Formatters.heading(heading))
                }
                row(L("meta.device"), value: "\(inspection?.proof?.deviceMarketingName ?? capture.deviceModel) (\(capture.deviceModel)) · \(capture.systemVersion)")
                if let optics = inspection?.optics, !optics.conciseLine.isEmpty {
                    row("Camera Optics", value: optics.conciseLine)
                }
                if let lens = inspection?.optics.lensModel, !lens.isEmpty {
                    row("Lens", value: lens)
                }
                if !capture.imported {
                    row(L("evidence.sequence"), value: "#\(capture.sequence)")
                }
                if let rawHash = inspection?.proof?.rawSensorSHA256 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "Raw Sensor SHA-256").font(.subheadline)
                        Text(verbatim: rawHash)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: L("meta.hash")).font(.subheadline)
                    Text(verbatim: capture.fileHash)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if !capture.imported {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: L("report.chain")).font(.subheadline)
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
        .navigationTitle(capture.room?.displayName ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task { await saveToPhotosLibrary() }
                } label: {
                    if savingToPhotos {
                        ProgressView().scaleEffect(0.8)
                    } else if savedToPhotos {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(BC.Color.sealed)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                .disabled(savingToPhotos)
                .accessibilityLabel(Text(verbatim: "Save to Photos"))

                ShareLink(item: capture.fileURL) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .task { await load() }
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
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
            } else {
                RoundedRectangle(cornerRadius: BC.Radius.md)
                    .fill(BC.Color.bgGrouped)
                    .frame(height: 280)
                    .overlay { ProgressView() }
            }
        case .video:
            VideoPlayer(player: player)
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
        }
    }

    private var statusPill: some View {
        Group {
            if capture.imported {
                StatusPill(verbatim: L("seal.imported"), systemImage: "photo.badge.plus", tone: .neutral)
            } else {
                StatusPill(verbatim: L("seal.sealedOnDevice"), systemImage: "checkmark.shield.fill", tone: .sealed)
            }
        }
    }

    @ViewBuilder private func checkResult(_ check: SealCheck) -> some View {
        switch check {
        case .valid:
            Label(L("seal.verified"), systemImage: "checkmark.seal.fill").foregroundStyle(BC.Color.sealed)
        case .fileChanged:
            Label(L("seal.fileChanged"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        case .fileMissing:
            Label(L("seal.fileMissing"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        case .chainBroken, .notSealed:
            Label(L("seal.broken"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        }
    }

    private func row(_ title: String, value: String) -> some View {
        LabeledContent(title) {
            Text(verbatim: value).multilineTextAlignment(.trailing)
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
            player = AVPlayer(url: url)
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
                try? await Task.sleep(for: .seconds(2.2))
                withAnimation { savedToPhotos = false }
            }
        } catch {
            Haptics.error()
            saveError = error.localizedDescription
        }
    }

    private func delete() {
        guard capture.imported else { return }
        EvidenceStore.shared.delete(fileName: capture.fileName)
        modelContext.delete(capture)
        try? modelContext.save()
        dismiss()
    }
}
