import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Built-in Anti-AI-Spoof Forensic Verifier:
/// Pick any photo from Photos or Files and check its embedded EXIF/IPTC proof
/// and Secure Enclave ECDSA P-256 hardware signature in real time.
struct VerifyPhotoView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var showingFileImporter = false
    @State private var analyzing = false
    @State private var previewImage: UIImage?
    @State private var fileSHA256: String?
    @State private var byteCount: Int = 0
    @State private var inspection: ForensicImagePackager.InspectionResult?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                VStack(spacing: BC.Space.md) {
                    IllustrationStage(imageName: "IllustrationSealChain", size: 140)

                    Text(verbatim: L("verify.title"))
                        .font(.title3.bold())

                    Text(verbatim: L("verify.intro"))
                        .font(.footnote)
                        .foregroundStyle(BC.Color.labelSecondary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: BC.Space.sm) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(L("verify.choosePhoto"), systemImage: "photo.on.rectangle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        Button {
                            Haptics.tap()
                            showingFileImporter = true
                        } label: {
                            Label(L("verify.chooseFile"), systemImage: "folder")
                        }
                        .buttonStyle(SecondaryPillButtonStyle())
                    }
                }
                .padding(.vertical, BC.Space.xs)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }

            if analyzing {
                Section {
                    HStack(spacing: BC.Space.sm) {
                        ProgressView()
                        Text(verbatim: L("verify.checking"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let inspection {
                Section {
                    verdictBanner(inspection)
                }

                if let previewImage {
                    Section {
                        Image(uiImage: previewImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 260)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                if let proof = inspection.proof {
                    Section(L("verify.section.proof")) {
                        detailRow(L("verify.row.stay"), proof.stayName)
                        detailRow(L("evidence.room"), proof.room)
                        detailRow(L("evidence.phase"), proof.phase)
                        detailRow(L("evidence.sequence"), "#\(proof.sequence)")
                        detailRow("UTC", proof.capturedAtUTC)
                        detailRow(L("evidence.uptime"), String(format: "%.3f s", locale: Locale(identifier: "en_US_POSIX"), proof.systemUptimeSeconds))
                        if let addr = proof.address, !addr.isEmpty {
                            detailRow(L("evidence.address"), addr)
                        }
                        if let lat = proof.latitude, let lon = proof.longitude {
                            detailRow("GPS", Formatters.coordinateDMS(lat, lon)
                                + (proof.horizontalAccuracyMeters.map { String(format: " ±%.1fm", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""))
                        }
                        if let alt = proof.altitudeMeters {
                            detailRow(L("report.altitude"), String(format: "%.1f m", locale: Locale(identifier: "en_US_POSIX"), alt))
                        }
                        if let hdg = proof.headingDegrees {
                            detailRow(L("meta.heading"), Formatters.heading(hdg))
                        }
                        detailRow(L("meta.device"), "\(proof.deviceMarketingName) (\(proof.deviceModelID)) · \(proof.systemVersion)")
                        detailRow(L("verify.row.key"), proof.hardwareBackedKey ? "Apple Secure Enclave (P-256)" : "Device Keychain (P-256)")
                        if !proof.optics.conciseLine.isEmpty {
                            detailRow(L("evidence.optics"), proof.optics.conciseLine)
                        }
                        if let lens = proof.optics.lensModel, !lens.isEmpty {
                            detailRow(L("evidence.lens"), lens)
                        }
                        monoRow(L("evidence.originalHash"), proof.rawSensorSHA256)
                        monoRow(L("verify.row.pubkey"), String(proof.publicKeyX963.prefix(40)) + "…")
                    }
                } else if !inspection.optics.conciseLine.isEmpty || inspection.optics.make != nil {
                    Section(L("verify.section.exif")) {
                        if let make = inspection.optics.make {
                            detailRow(L("verify.row.make"), make)
                        }
                        if let model = inspection.optics.model {
                            detailRow(L("verify.row.model"), model)
                        }
                        if !inspection.optics.conciseLine.isEmpty {
                            detailRow(L("evidence.optics"), inspection.optics.conciseLine)
                        }
                    }
                }

                if let fileSHA256 {
                    Section(L("verify.section.file")) {
                        detailRow(L("verify.row.size"), ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file))
                        monoRow(L("meta.hash") + " SHA-256", fileSHA256)
                    }
                }
            }
        }
        .navigationTitle(L("verify.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await inspectPhotosItem(item) }
        }
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                Task { await inspectFileURL(url) }
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func verdictBanner(_ res: ForensicImagePackager.InspectionResult) -> some View {
        if let proof = res.proof, res.signatureValid {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title)
                    .foregroundStyle(BC.Color.sealed)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: L("verify.result.ok"))
                        .font(.headline)
                        .foregroundStyle(BC.Color.sealed)
                    Text(verbatim: proof.hardwareBackedKey
                         ? L("verify.result.ok.enclave")
                         : L("verify.result.ok.device"))
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
            }
            .padding(.vertical, 4)
        } else if res.proof != nil {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: "xmark.shield.fill")
                    .font(.title)
                    .foregroundStyle(BC.Color.danger)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: L("verify.result.bad"))
                        .font(.headline)
                        .foregroundStyle(BC.Color.danger)
                    Text(verbatim: L("verify.result.bad.body"))
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
            }
            .padding(.vertical, 4)
        } else {
            HStack(spacing: BC.Space.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title)
                    .foregroundStyle(BC.Color.warning)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: L("verify.result.none"))
                        .font(.headline)
                        .foregroundStyle(BC.Color.warning)
                    Text(verbatim: L("verify.result.none.body"))
                        .font(.caption)
                        .foregroundStyle(BC.Color.labelSecondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(verbatim: value)
                .multilineTextAlignment(.trailing)
        }
    }

    private func monoRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.subheadline)
            Text(verbatim: value)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private func inspectPhotosItem(_ item: PhotosPickerItem) async {
        analyzing = true
        defer { analyzing = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                errorMessage = L("seal.fileMissing")
                return
            }
            runInspection(on: data)
        } catch {
            Haptics.error()
            errorMessage = error.localizedDescription
        }
    }

    private func inspectFileURL(_ url: URL) async {
        analyzing = true
        defer { analyzing = false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try await Task.detached(priority: .userInitiated) {
                try Data(contentsOf: url)
            }.value
            runInspection(on: data)
        } catch {
            Haptics.error()
            errorMessage = error.localizedDescription
        }
    }

    private func runInspection(on data: Data) {
        let ui = UIImage(data: data)
        let hash = Sealer.sha256(data)
        let res = ForensicImagePackager.inspect(data: data)

        previewImage = ui
        byteCount = data.count
        fileSHA256 = hash
        inspection = res

        if res.proof != nil && res.signatureValid {
            Haptics.sealConfirmed()
        } else if res.proof != nil {
            Haptics.error()
        } else {
            Haptics.warning()
        }
    }
}
